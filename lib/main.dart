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

  // Restore cached session immediately so reopening works offline without re-login.
  final isAuthed = currentUser != null;
  final cachedRole = UserRole.fromKey(prefs.getString(AppConstants.prefLastRole));
  final cachedVendorId = prefs.getString(AppConstants.prefVendorId) ?? (currentUser?.uid ?? '');
  final cachedRefId = prefs.getString(AppConstants.prefRefId) ?? '';
  final cachedPlantCode = prefs.getString(AppConstants.prefPlantCode) ?? '';
  final cachedSubExpiresAt = prefs.getInt(AppConstants.prefSubExpiresAt) ?? 0;
  final cachedSubActiveFlag = prefs.getBool(AppConstants.prefSubActive) ?? true;
  final now = DateTime.now().millisecondsSinceEpoch;
  final cachedSubValid = cachedRole == UserRole.admin ||
      (cachedSubActiveFlag && (cachedSubExpiresAt <= 0 || cachedSubExpiresAt > now));

  try {
    await NotificationService.instance.initialize();
  } catch (_) {
    // Ignore on unsupported test/desktop platforms.
  }

  runApp(
    ProviderScope(
      overrides: [
        onboardingDoneProvider.overrideWith((_) => onboardingDone),
        demoModeProvider.overrideWith((_) => false),
        isAuthenticatedProvider.overrideWith((_) => isAuthed),
        userRoleProvider.overrideWith((_) => isAuthed ? cachedRole : UserRole.vendor),
        activeVendorIdProvider.overrideWith((_) => cachedVendorId),
        currentRefIdProvider.overrideWith((_) => cachedRefId),
        plantCodeProvider.overrideWith((_) => cachedPlantCode),
        subscriptionExpiresAtProvider.overrideWith((_) => cachedSubExpiresAt),
        subscriptionActiveProvider.overrideWith((_) => cachedSubValid),
      ],
      child: const WaterFlowApp(),
    ),
  );
}
