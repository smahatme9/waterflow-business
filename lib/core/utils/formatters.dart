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
      'pa': upiId,
      'pn': payeeName,
      'am': amount.toStringAsFixed(2),
      'cu': 'INR',
      'tn': note,
    };
    return Uri(scheme: 'upi', host: 'pay', queryParameters: params).toString();
  }
}
