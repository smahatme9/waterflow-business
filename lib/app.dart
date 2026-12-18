import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/constants/app_constants.dart';
import 'core/router/app_router.dart';
import 'core/services/account_provision_service.dart';
import 'core/services/notification_service.dart';
import 'core/theme/app_theme.dart';
import 'data/models/enums.dart';
import 'data/models/order_model.dart';
import 'data/repositories/providers.dart';
import 'features/subscription/app_blocked_screen.dart';

class WaterFlowApp extends ConsumerStatefulWidget {
  const WaterFlowApp({super.key});

  @override
  ConsumerState<WaterFlowApp> createState() => _WaterFlowAppState();
}

class _WaterFlowAppState extends ConsumerState<WaterFlowApp> with WidgetsBindingObserver {
  bool _syncing = false;
  StreamSubscription<OrderModel>? _orderAlarmSub;
  String? _alarmListenKey;
  final Set<String> _seenAlarmOrderIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.instance.onAlarmTriggered = _handleAlarmPayload;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncSessionWithServer();
      _syncOrderAlarmListener();
    });
  }

  @override
  void dispose() {
    _orderAlarmSub?.cancel();
    _orderAlarmSub = null;
    if (NotificationService.instance.onAlarmTriggered == _handleAlarmPayload) {
      NotificationService.instance.onAlarmTriggered = null;
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _handleAlarmPayload(String payload) {
    final orderId = NotificationService.parseAlarmOrderId(payload);
    if (orderId == null || !mounted) return;
    ref.read(appRouterProvider).push('/alarm/$orderId');
  }

  /// Listens for newly created pending orders ONLY on Vendor/Staff devices (BUG-15).
  void _syncOrderAlarmListener() {
    if (!mounted) return;
    final isDemo = ref.read(demoModeProvider);
    final authed = ref.read(isAuthenticatedProvider);
    final subActive = ref.read(subscriptionActiveProvider);
    final role = ref.read(userRoleProvider);
    final vendorId = ref.read(activeVendorIdProvider).trim();

    final shouldListen = !isDemo &&
        authed &&
        subActive &&
        vendorId.isNotEmpty &&
        (role == UserRole.vendor || role == UserRole.staff);

    if (!shouldListen) {
      _orderAlarmSub?.cancel();
      _orderAlarmSub = null;
      _alarmListenKey = null;
      return;
    }

    final key = '$vendorId:${role.key}';
    if (_alarmListenKey == key && _orderAlarmSub != null) return;

    _orderAlarmSub?.cancel();
    _alarmListenKey = key;
    final listeningSinceMs = DateTime.now().millisecondsSinceEpoch;
    final repo = ref.read(waterRepositoryProvider);

    _orderAlarmSub = repo.watchNewPendingOrders(sinceMs: listeningSinceMs).listen(
      (order) async {
        if (!mounted) return;
        final currentRole = ref.read(userRoleProvider);
        if (!NotificationService.shouldTriggerOrderAlarm(
          role: currentRole,
          order: order,
          listeningSinceMs: listeningSinceMs,
          seenOrderIds: _seenAlarmOrderIds,
        )) {
          return;
        }
        _seenAlarmOrderIds.add(order.id);
        ref.read(dataRefreshProvider.notifier).state++;
        try {
          await NotificationService.instance.showOrderAlarm(
            id: order.id.hashCode & 0x7fffffff,
            orderId: order.id,
            title: 'New Order: ${order.customerName}',
            body: '${order.quantity}x ${order.productName}',
          );
        } catch (_) {
          // Ignore notification channel errors on unsupported platforms or denied permissions.
        }
      },
      onError: (_) {},
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncSessionWithServer();
      _syncOrderAlarmListener();
    }
  }

  /// Background verification of cached auto-login session against live Firebase RTDB.
  /// If Master Admin blocks/renews a Vendor, or Vendor deactivates Staff/Customer,
  /// this updates local state & SharedPreferences immediately without manual re-login.
  /// Network errors are ignored so offline reopening continues to work smoothly.
  Future<void> _syncSessionWithServer() async {
    if (_syncing || !mounted) return;
    if (ref.read(demoModeProvider) || !ref.read(isAuthenticatedProvider)) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      await AccountProvisionService.signOutAndClearSession(ref);
      return;
    }

    _syncing = true;
    try {
      final repo = ref.read(waterRepositoryProvider);
      final isAdmin = await repo.isAdmin(user.uid);
      if (!mounted) return;
      if (isAdmin) {
        if (ref.read(userRoleProvider) != UserRole.admin) {
          ref.read(userRoleProvider.notifier).state = UserRole.admin;
          ref.read(subscriptionActiveProvider.notifier).state = true;
        }
        return;
      }

      final profile = await repo.getUserProfile(user.uid);
      if (!mounted) return;
      if (profile == null || !profile.active || profile.vendorId.isEmpty) {
        await AccountProvisionService.signOutAndClearSession(ref);
        return;
      }

      if (ref.read(activeVendorIdProvider) != profile.vendorId) {
        ref.read(activeVendorIdProvider.notifier).state = profile.vendorId;
      }
      if (ref.read(currentRefIdProvider) != profile.refId) {
        ref.read(currentRefIdProvider.notifier).state = profile.refId;
      }
      if (ref.read(userRoleProvider) != profile.role) {
        ref.read(userRoleProvider.notifier).state = profile.role;
      }

      // Refresh app config so maintenance / minVersionCode changes take effect.
      ref.invalidate(appConfigProvider);

      final vendor = await ref.read(waterRepositoryProvider).getVendorOrNull();
      if (!mounted) return;
      if (vendor == null) {
        await AccountProvisionService.signOutAndClearSession(ref);
        return;
      }
      final subValid = vendor.isSubscriptionValid;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(AppConstants.prefLastRole, profile.role.key);
      await prefs.setString(AppConstants.prefVendorId, profile.vendorId);
      await prefs.setString(AppConstants.prefRefId, profile.refId);
      await prefs.setString(AppConstants.prefPlantCode, vendor.plantCode);
      await prefs.setBool(AppConstants.prefSubActive, subValid);
      await prefs.setInt(AppConstants.prefSubExpiresAt, vendor.expiresAt);

      if (ref.read(plantCodeProvider) != vendor.plantCode) {
        ref.read(plantCodeProvider.notifier).state = vendor.plantCode;
      }
      if (ref.read(subscriptionExpiresAtProvider) != vendor.expiresAt) {
        ref.read(subscriptionExpiresAtProvider.notifier).state = vendor.expiresAt;
      }
      if (ref.read(subscriptionActiveProvider) != subValid) {
        ref.read(subscriptionActiveProvider.notifier).state = subValid;
      }
      _syncOrderAlarmListener();
    } catch (_) {
      // Offline or transient RTDB error: keep cached session active.
    } finally {
      _syncing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(isAuthenticatedProvider, (_, __) => _syncOrderAlarmListener());
    ref.listen<UserRole>(userRoleProvider, (_, __) => _syncOrderAlarmListener());
    ref.listen<String>(activeVendorIdProvider, (_, __) => _syncOrderAlarmListener());
    ref.listen<bool>(subscriptionActiveProvider, (_, __) => _syncOrderAlarmListener());
    ref.listen<bool>(demoModeProvider, (_, __) => _syncOrderAlarmListener());

    final router = ref.watch(appRouterProvider);
    final authed = ref.watch(isAuthenticatedProvider);
    final role = ref.watch(userRoleProvider);
    final blockReason = (authed && role != UserRole.admin)
        ? ref.watch(appConfigProvider).valueOrNull?.blockReasonFor(
              role: role,
              currentVersionCode: AppConstants.appVersionCode,
            )
        : null;

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      routerConfig: router,
      builder: (context, child) {
        if (blockReason != null) {
          return AppBlockedScreen(reason: blockReason);
        }
        return child ?? const SizedBox.shrink();
      },
    );
  }
}
