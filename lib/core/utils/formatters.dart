import 'package:intl/intl.dart';

class AppFormatters {
  AppFormatters._();

  static final NumberFormat _inr = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  static final NumberFormat _inrDecimal = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  static final DateFormat _dayKey = DateFormat('yyyy-MM-dd');
  static final DateFormat _displayDate = DateFormat('dd MMM yyyy');
  static final DateFormat _displayDateTime = DateFormat('dd MMM, hh:mm a');

  static String currency(num amount, {bool decimals = false}) {
    return decimals ? _inrDecimal.format(amount) : _inr.format(amount);
  }

  static String dateKey(DateTime date) => _dayKey.format(date);

  static String displayDate(DateTime date) => _displayDate.format(date);

  static String displayDateTime(DateTime date) => _displayDateTime.format(date);

  static String normalizePhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length == 10) return '91$digits';
    return digits;
  }

  static String buildUpiUri({
    required String upiId,
    required String payeeName,
    required double amount,
    String note = 'Water Bill Payment',
  }) {
    final params = <String, String>{
      'pa': upiId.trim(),
      'pn': payeeName.trim(),
      // No amount (static QR) -> omit `am` so UPI apps let the payer type it.
      // `am=0.00` is rejected by many apps.
      if (amount > 0) 'am': amount.toStringAsFixed(2),
      'cu': 'INR',
      if (note.trim().isNotEmpty) 'tn': note.trim(),
    };
    // Dart encodes spaces as '+' in query strings; UPI apps expect '%20'
    // (a real '+' in a value is already encoded as '%2B', so this is safe).
    return Uri(scheme: 'upi', host: 'pay', queryParameters: params)
        .toString()
        .replaceAll('+', '%20');
  }
}
