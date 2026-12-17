import 'package:flutter/services.dart';
import '../constants/app_constants.dart';

class AlarmScreenChannel {
  static const MethodChannel _channel = MethodChannel(AppConstants.alarmScreenChannel);

  Future<bool> showOnLock(bool on) async {
    try {
      final ok = await _channel.invokeMethod<bool>('showOnLock', {'on': on});
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> unlock() async {
    try {
      final ok = await _channel.invokeMethod<bool>('unlock');
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
