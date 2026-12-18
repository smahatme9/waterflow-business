import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/app_constants.dart';
import '../../data/models/enums.dart';
import '../../data/repositories/providers.dart';
import '../../features/accounting/accounting_screen.dart';
import '../../features/admin/master_admin_screen.dart';
import '../../features/auth/auth_screen.dart';
import '../../features/billing/billing_screen.dart';
import '../../features/customers/customer_detail_screen.dart';
import '../../features/customers/customer_form_screen.dart';
import '../../features/customers/customers_screen.dart';
import '../../features/customers/monthly_card_screen.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/deliveries/deliveries_screen.dart';
import '../../features/groups/groups_screen.dart';
import '../../features/inventory/inventory_screen.dart';
import '../../features/maintenance/maintenance_screen.dart';
import '../../features/maps/map_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/orders/order_alarm_screen.dart';
import '../../features/orders/orders_screen.dart';
import '../../features/qr/qr_screen.dart';
import '../../features/reports/reports_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/staff/staff_screen.dart';
import '../../features/subscription/app_blocked_screen.dart';
import '../../features/subscription/subscription_locked_screen.dart';
import '../widgets/main_shell.dart';

/// Pure, testable centralized redirect logic for GoRouter (BUG-11).
class AppRouterLogic {
  static const Set<String> _vendorOnlyExact = {
    '/staff',
    '/accounting',
    '/reports',
    '/maintenance',
    '/groups',
    '/admin',
  };

  static const Set<String> _customerBlockedExact = {
    '/staff',
    '/groups',
    '/qr',
    '/maps',
    '/inventory',
    '/accounting',
    '/reports',
    '/maintenance',
    '/customers',
    '/customers/new',
    '/deliveries',
    '/admin',
  };

  static String? redirect({
    required String location,
    required bool onboardingDone,
    required bool authed,
    required UserRole role,
    required String currentRefId,
    required bool subActive,
    required String? blockReason,
  }) {
    if (!onboardingDone) {
      return location == '/onboarding' ? null : '/onboarding';
    }

    if (!authed) {
      return (location == '/auth' || location == '/onboarding') ? null : '/auth';
    }

    // Master Admin is never blocked by maintenance/update or subscription gates.
    if (role == UserRole.admin) {
      if (location == '/auth' ||
          location == '/onboarding' ||
          location == '/subscription-locked' ||
          location == '/app-blocked' ||
          location == '/dashboard') {
        return '/admin';
      }
      return null;
    }

    if (blockReason != null && blockReason.isNotEmpty) {
      return location == '/app-blocked' ? null : '/app-blocked?reason=$blockReason';
    }

    if (!subActive) {
      if (location == '/subscription-locked' || location == '/settings') {
        return null;
      }
      return '/subscription-locked';
    }

    // Authenticated, active non-admin leaving entry/block routes.
    if (location == '/auth' ||
        location == '/onboarding' ||
        location == '/subscription-locked' ||
        location == '/app-blocked') {
      return '/dashboard';
    }

    // Customer role guards: restrict to own profile/card, dashboard, orders, billing, settings.
    if (role == UserRole.customer) {
      if (_customerBlockedExact.contains(location) ||
          location.startsWith('/customers/edit/') ||
          location.startsWith('/v/') ||
          location.startsWith('/alarm/')) {
        return '/dashboard';
      }
      if (location.startsWith('/c/')) {
        final targetId = location.substring('/c/'.length).split('/').first;
        if (currentRefId.isEmpty || targetId != currentRefId) {
          return '/dashboard';
        }
      } else if (location.startsWith('/customers/')) {
        final targetId = location.substring('/customers/'.length).split('/').first;
        if (currentRefId.isEmpty || targetId != currentRefId) {
          return '/dashboard';
        }
      }
      return null;
    }

    // Staff role guards: block vendor-only admin/finance screens.
    if (role == UserRole.staff) {
      if (_vendorOnlyExact.contains(location) || location.startsWith('/customers/edit/')) {
        return '/dashboard';
      }
    }

    // Vendor cannot access Master Admin panel.
    if (role == UserRole.vendor && location == '/admin') {
      return '/dashboard';
    }

    return null;
  }
}

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();

  // Listen to auth/config/role changes WITHOUT recreating GoRouter.
  // Recreating GoRouter on every triggerRefresh(ref) previously kicked users back to /dashboard.
  ref.listen(onboardingDoneProvider, (_, __) => refreshNotifier.refresh());
  ref.listen(isAuthenticatedProvider, (_, __) => refreshNotifier.refresh());
  ref.listen(userRoleProvider, (_, __) => refreshNotifier.refresh());
  ref.listen(currentRefIdProvider, (_, __) => refreshNotifier.refresh());
  ref.listen(subscriptionActiveProvider, (_, __) => refreshNotifier.refresh());
  ref.listen(appConfigProvider, (_, __) => refreshNotifier.refresh());

  final onboardingDone = ref.read(onboardingDoneProvider);
  final authed = ref.read(isAuthenticatedProvider);
  final role = ref.read(userRoleProvider);
  final subActive = ref.read(subscriptionActiveProvider);
  final blockReason = (authed && role != UserRole.admin)
      ? ref.read(appConfigProvider).valueOrNull?.blockReasonFor(
            role: role,
            currentVersionCode: AppConstants.appVersionCode,
          )
      : null;

  String initial;
  if (!onboardingDone) {
    initial = '/onboarding';
  } else if (!authed) {
    initial = '/auth';
  } else if (role == UserRole.admin) {
    initial = '/admin';
  } else if (blockReason != null) {
    initial = '/app-blocked?reason=$blockReason';
  } else if (!subActive) {
    initial = '/subscription-locked';
  } else {
    initial = '/dashboard';
  }

  final router = GoRouter(
    initialLocation: initial,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final liveOnboarding = ref.read(onboardingDoneProvider);
      final liveAuthed = ref.read(isAuthenticatedProvider);
      final liveRole = ref.read(userRoleProvider);
      final liveRefId = ref.read(currentRefIdProvider);
      final liveSubActive = ref.read(subscriptionActiveProvider);
      final liveBlockReason = (liveAuthed && liveRole != UserRole.admin)
          ? ref.read(appConfigProvider).valueOrNull?.blockReasonFor(
                role: liveRole,
                currentVersionCode: AppConstants.appVersionCode,
              )
          : null;

      return AppRouterLogic.redirect(
        location: state.matchedLocation,
        onboardingDone: liveOnboarding,
        authed: liveAuthed,
        role: liveRole,
        currentRefId: liveRefId,
        subActive: liveSubActive,
        blockReason: liveBlockReason,
      );
    },
    routes: [
      GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
      GoRoute(path: '/auth', builder: (_, __) => const AuthScreen()),
      GoRoute(path: '/admin', builder: (_, __) => const MasterAdminScreen()),
      GoRoute(
        path: '/app-blocked',
        builder: (_, state) => AppBlockedScreen(reason: state.uri.queryParameters['reason'] ?? 'maintenance'),
      ),
      GoRoute(path: '/subscription-locked', builder: (_, __) => const SubscriptionLockedScreen()),
      GoRoute(path: '/v/:vendorId', builder: (_, __) => const DashboardScreen()),
      GoRoute(path: '/c/:customerId', builder: (_, state) => CustomerDetailScreen(customerId: state.pathParameters['customerId'] ?? '')),
      GoRoute(
        path: '/alarm/:orderId',
        builder: (_, state) => OrderAlarmScreen(orderId: state.pathParameters['orderId'] ?? ''),
      ),
      ShellRoute(
        builder: (_, __, child) => MainShell(child: child),
        routes: [
          GoRoute(path: '/dashboard', builder: (_, __) => const DashboardScreen()),
          GoRoute(path: '/customers', builder: (_, __) => const CustomersScreen()),
          GoRoute(path: '/deliveries', builder: (_, __) => const DeliveriesScreen()),
          GoRoute(path: '/orders', builder: (_, __) => const OrdersScreen()),
          GoRoute(path: '/billing', builder: (_, __) => const BillingScreen()),
        ],
      ),
      GoRoute(path: '/customers/new', builder: (_, __) => const CustomerFormScreen()),
      GoRoute(
        path: '/customers/edit/:id',
        builder: (_, state) => CustomerFormScreen(customerId: state.pathParameters['id']),
      ),
      GoRoute(
        path: '/customers/:id',
        builder: (_, state) => CustomerDetailScreen(customerId: state.pathParameters['id'] ?? ''),
      ),
      GoRoute(
        path: '/customers/:id/card',
        builder: (_, state) => MonthlyCardScreen(customerId: state.pathParameters['id'] ?? ''),
      ),
      GoRoute(path: '/groups', builder: (_, __) => const GroupsScreen()),
      GoRoute(path: '/qr', builder: (_, __) => const QrScreen()),
      GoRoute(path: '/maps', builder: (_, __) => const MapScreen()),
      GoRoute(path: '/inventory', builder: (_, __) => const InventoryScreen()),
      GoRoute(path: '/accounting', builder: (_, __) => const AccountingScreen()),
      GoRoute(path: '/reports', builder: (_, __) => const ReportsScreen()),
      GoRoute(path: '/staff', builder: (_, __) => const StaffScreen()),
      GoRoute(path: '/maintenance', builder: (_, __) => const MaintenanceScreen()),
      GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
    ],
  );

  ref.onDispose(() {
    refreshNotifier.dispose();
    router.dispose();
  });

  return router;
});
