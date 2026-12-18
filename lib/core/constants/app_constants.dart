class AppConstants {
  AppConstants._();

  static const String appName = 'WaterFlow Business';
  static const int appVersionCode = int.fromEnvironment('APP_VERSION_CODE', defaultValue: 1);
  static const String billShareChannel = 'waterapp/bill_share';
  static const String alarmScreenChannel = 'waterapp/alarm_screen';
  static const String alarmChannelId = 'order_alarm_channel';
  static const String alarmPayloadPrefix = 'order_alarm:';
  static const String deepLinkHost = 'waterflow.example.com';

  // Subscription plans
  static const String planTrial = 'trial';
  static const String plan4M = 'plan_4m';
  static const String plan12M = 'plan_12m';
  static const int trialDays = 30;
  static const int plan4MDays = 120;
  static const int plan12MDays = 365;
  static const int plan4MPrice = 999;
  static const int plan12MPrice = 1999;

  // SharedPreferences keys
  static const String prefOnboardingDone = 'onboarding_done';
  static const String prefDemoMode = 'demo_mode_enabled';
  static const String prefLastRole = 'last_user_role';
  static const String prefVendorId = 'active_vendor_id';
  static const String prefRefId = 'active_ref_id';
  static const String prefPlantCode = 'active_plant_code';
  static const String prefSubActive = 'sub_active';
  static const String prefSubExpiresAt = 'sub_expires_at';

  /// Deterministic internal email used behind the scenes for Staff / Customer
  /// login so field users only enter Mobile Number + 4-Digit PIN (+ optional Plant Code).
  static String staffCustomerEmail({
    required String phone,
    String plantCode = '',
  }) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    final last10 = digits.length > 10 ? digits.substring(digits.length - 10) : digits;
    final cleanCode = plantCode.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (cleanCode.isEmpty) {
      return 'u_$last10@waterflow.app';
    }
    return '${cleanCode}_$last10@waterflow.app';
  }

  /// Firebase Email/Password requires >= 6 characters. Pad the 4-digit PIN deterministically.
  static String pinToFirebasePassword(String pin) {
    final cleanPin = pin.trim().replaceAll(RegExp(r'\D'), '');
    return 'WF#$cleanPin#2026';
  }
}
