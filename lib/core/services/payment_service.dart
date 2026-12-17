import 'package:url_launcher/url_launcher.dart';
import '../utils/formatters.dart';

abstract class PaymentGatewayAdapter {
  Future<bool> initiatePayment({
    required String orderId,
    required double amount,
    required String payeeUpiId,
    required String payeeName,
    required String customerPhone,
  });
}

/// Default zero-dependency UPI Intent launcher (works with PhonePe, GPay, Paytm, BHIM).
/// Swap this class with a PayU CheckoutPro implementation when adding merchant keys.
class UpiIntentPaymentAdapter implements PaymentGatewayAdapter {
  @override
  Future<bool> initiatePayment({
    required String orderId,
    required double amount,
    required String payeeUpiId,
    required String payeeName,
    required String customerPhone,
  }) async {
    final uri = Uri.parse(
      AppFormatters.buildUpiUri(
        upiId: payeeUpiId,
        payeeName: payeeName,
        amount: amount,
        note: 'Order $orderId',
      ),
    );
    if (await canLaunchUrl(uri)) {
      return launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    return false;
  }
}
