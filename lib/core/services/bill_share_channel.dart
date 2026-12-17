import 'package:flutter/services.dart';
import '../constants/app_constants.dart';
import '../utils/formatters.dart';

class BillShareChannel {
  static const MethodChannel _channel = MethodChannel(AppConstants.billShareChannel);

  Future<List<String>> getInstalledWhatsAppApps() async {
    try {
      final result = await _channel.invokeMethod<List<dynamic>>('whatsAppApps');
      return result?.map((e) => e.toString()).toList() ?? const [];
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  Future<bool> sendPdf({
    required String filePath,
    String? packageName,
    String? phone,
  }) async {
    try {
      final normalized = phone != null && phone.isNotEmpty
          ? AppFormatters.normalizePhone(phone)
          : null;
      final ok = await _channel.invokeMethod<bool>('sendPdf', {
        'path': filePath,
        'package': packageName,
        'phone': normalized,
      });
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
