import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app.dart';
import 'core/constants/app_constants.dart';
import 'core/services/notification_service.dart';
import 'data/models/enums.dart';
import 'data/repositories/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final onboardingDone = prefs.getBool(AppConstants.prefOnboardingDone) ?? false;

  // Live production Firebase mode (Demo Mode disabled).
  User? currentUser;
  try {
    await Firebase.initializeApp();
    FirebaseDatabase.instance.setPersistenceEnabled(true);
    currentUser = FirebaseAuth.instance.currentUser;
  } catch (_) {
    // Handle initialization failure gracefully if config is missing.
  }

  // Restore cached session immediately so reopening works even offline.
  final cachedRoleKey = prefs.getString(AppConstants.prefLastRole);
  final cachedVendorId = prefs.getString(AppConstants.prefVendorId);
  final cachedRefId = prefs.getString(AppConstants.prefLastRefId) ?? '';
  final cachedPlantCode = prefs.getString(AppConstants.prefPlantCode) ?? '';

  final isAuthed = currentUser != null;
  final restoredRole = isAuthed ? UserRole.fromKey(cachedRoleKey) : UserRole.vendor;
  final restoredVendorId = isAuthed
      ? ((cachedVendorId != null && cachedVendorId.isNotEmpty) ? cachedVendorId : currentUser.uid)
      : '';

  try {
    await NotificationService.instance.initialize();
  } catch (_) {
    // Ignore on unsupported test/desktop platforms.
  }

  final container = ProviderContainer(
    overrides: [
      onboardingDoneProvider.overrideWith((_) => onboardingDone),
      demoModeProvider.overrideWith((_) => false),
      isAuthenticatedProvider.overrideWith((_) => isAuthed),
      userRoleProvider.overrideWith((_) => restoredRole),
      activeVendorIdProvider.overrideWith((_) => restoredVendorId),
      activeRefIdProvider.overrideWith((_) => isAuthed ? cachedRefId : ''),
      activePlantCodeProvider.overrideWith((_) => isAuthed ? cachedPlantCode : ''),
    ],
  );

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const WaterFlowApp(),
    ),
  );

  // Verify fresh role, admin flag, and vendor subscription status in the background.
  if (currentUser != null) {
    final uid = currentUser.uid;
    Future<void>.microtask(() async {
      try {
        final result = await container.read(saasServiceProvider).resolveUserAccess(uid);
        container.read(userRoleProvider.notifier).state = result.role;
        if (result.vendorId.isNotEmpty) {
          container.read(activeVendorIdProvider.notifier).state = result.vendorId;
          await prefs.setString(AppConstants.prefVendorId, result.vendorId);
        }
        container.read(activeRefIdProvider.notifier).state = result.refId;
        container.read(accessStatusProvider.notifier).state = result.statusKey;
        container.read(accessReasonProvider.notifier).state = result.reason;
        if (result.vendor != null && result.vendor!.plantCode.isNotEmpty) {
          container.read(activePlantCodeProvider.notifier).state = result.vendor!.plantCode;
          await prefs.setString(AppConstants.prefPlantCode, result.vendor!.plantCode);
        }
        await prefs.setString(AppConstants.prefLastRole, result.role.key);
        await prefs.setString(AppConstants.prefLastRefId, result.refId);
        await prefs.setString(AppConstants.prefAuthUid, uid);
      } catch (_) {
        // Keep cached offline session intact if network is unreachable.
      }
    });
  }
}
