import 'dart:math';
import '../constants/app_constants.dart';

class AuthHelpers {
  AuthHelpers._();

  static final Random _rng = Random.secure();

  /// Returns normalized 10-digit Indian mobile number, or empty string if invalid.
  static String normalize10DigitPhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 10) return digits;
    if (digits.length == 12 && digits.startsWith('91')) {
      return digits.substring(2);
    }
    if (digits.length == 11 && digits.startsWith('0')) {
      return digits.substring(1);
    }
    return '';
  }

  /// Returns +91XXXXXXXXXX or empty string if invalid.
  static String formatE164Phone(String raw) {
    final ten = normalize10DigitPhone(raw);
    return ten.length == 10 ? '+91$ten' : '';
  }

  /// Generates a random 4-digit PIN (1000-9999).
  static String generatePin() => (1000 + _rng.nextInt(9000)).toString();

  /// Generates a short unique uppercase plant code like WF482A.
  static String generatePlantCode([String? seed]) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    if (seed != null && seed.length >= 3) {
      final hash = seed.codeUnits.fold<int>(0, (a, b) => (a * 31 + b) & 0xFFFF);
      final c1 = chars[hash % chars.length];
      final c2 = chars[(hash >> 4) % chars.length];
      final digits = (100 + (hash % 900)).toString();
      return 'WF$digits$c1$c2';
    }
    final digits = (100 + _rng.nextInt(900)).toString();
    final suffix = chars[_rng.nextInt(chars.length)];
    return 'WF$digits$suffix';
  }

  /// Deterministic internal Firebase Auth email for Staff/Customer phone+PIN login.
  /// Invisible to the end user.
  static String internalMemberEmail({
    required String phone,
    String plantCode = '',
  }) {
    final ten = normalize10DigitPhone(phone);
    final code = plantCode.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final prefix = code.isNotEmpty ? code : 'wf';
    return '${prefix}_$ten@${AppConstants.internalAuthDomain}';
  }

  /// Maps a 4-digit PIN to a Firebase-compatible padded password (6+ chars).
  static String pinToPassword(String pin) {
    final clean = pin.replaceAll(RegExp(r'\D'), '');
    return 'wf#$clean!2026';
  }

  /// Builds a WhatsApp click-to-chat URL with encoded message.
  static String buildWhatsAppShareUrl({
    required String phone,
    required String message,
  }) {
    final ten = normalize10DigitPhone(phone);
    final digits = ten.isNotEmpty ? '91$ten' : phone.replaceAll(RegExp(r'\D'), '');
    final encoded = Uri.encodeComponent(message);
    return 'https://wa.me/$digits?text=$encoded';
  }

  /// Builds a ready-to-share WhatsApp login message for Staff or Customer.
  static String buildMemberLoginMessage({
    required String businessName,
    required String memberName,
    required String roleLabel,
    required String plantCode,
    required String phone,
    required String pin,
  }) {
    final ten = normalize10DigitPhone(phone);
    return [
      'Namaste $memberName,',
      'Your WaterFlow Business ($roleLabel) login for *$businessName* is ready.',
      '',
      'Plant Code: ${plantCode.isNotEmpty ? plantCode : 'Optional'}',
      'Mobile: +91 $ten',
      '4-Digit PIN: $pin',
      '',
      'Open WaterFlow Business -> select "Staff / Customer" tab -> enter Mobile, PIN, and Plant Code to sign in.',
    ].join('\n');
  }
}
