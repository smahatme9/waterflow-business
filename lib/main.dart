import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app.dart';
import 'core/constants/app_constants.dart';
import 'core/services/notification_service.dart';
import 'data/repositories/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final onboardingDone = prefs.getBool(AppConstants.prefOnboardingDone) ?? false;
  final demoMode = prefs.getBool(AppConstants.prefDemoMode) ?? true;

  // Attempt Firebase initialization gracefully so Local Demo Mode works without google-services.json.
  try {
    await Firebase.initializeApp();
    FirebaseDatabase.instance.setPersistenceEnabled(true);
  } catch (_) {
    // Firebase credentials not configured yet; Local Demo Mode remains available.
  }

  try {
    await NotificationService.instance.initialize();
  } catch (_) {
    // Ignore on unsupported test/desktop platforms.
  }

  runApp(
    ProviderScope(
      overrides: [
        onboardingDoneProvider.overrideWith((_) => onboardingDone),
        demoModeProvider.overrideWith((_) => demoMode),
      ],
      child: const WaterFlowApp(),
    ),
  );
}
