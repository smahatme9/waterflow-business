class AppConstants {
  AppConstants._();

  static const String appName = 'WaterFlow Business';
  static const String billShareChannel = 'waterapp/bill_share';
  static const String alarmScreenChannel = 'waterapp/alarm_screen';
  static const String alarmChannelId = 'order_alarm_channel';
  static const String alarmPayloadPrefix = 'order_alarm:';
  static const String deepLinkHost = 'waterflow.example.com';

  // SharedPreferences keys
  static const String prefOnboardingDone = 'onboarding_done';
  static const String prefDemoMode = 'demo_mode_enabled';
  static const String prefLastRole = 'last_user_role';
  static const String prefVendorId = 'active_vendor_id';
  static const String prefLastRefId = 'last_ref_id';
  static const String prefAuthUid = 'last_auth_uid';
  static const String prefPlantCode = 'last_plant_code';

  // SaaS config (no hardcoded passwords anywhere)
  static const String internalAuthDomain = 'waterflow.app';
  static const String adminEmail = 'smahatme11@gmail.com';
  static const int trialDays = 30;
  static const int plan4mDays = 120;
  static const int plan4mPrice = 999;
  static const int plan12mDays = 365;
  static const int plan12mPrice = 1999;
  static const int expiringSoonDays = 7;

  static const Duration rtdbTimeout = Duration(seconds: 12);
}
