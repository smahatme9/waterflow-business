import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../constants/app_constants.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  void Function(String payload)? onAlarmTriggered;

  Future<void> initialize() async {
    const androidSettings = AndroidInitializationSettings('@android:drawable/ic_dialog_info');
    const settings = InitializationSettings(android: androidSettings);
    await _plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload ?? '';
        if (payload.startsWith(AppConstants.alarmPayloadPrefix)) {
          onAlarmTriggered?.call(payload);
        }
      },
    );

    const channel = AndroidNotificationChannel(
      AppConstants.alarmChannelId,
      'Incoming Order Alarms',
      description: 'High-priority full-screen alerts for incoming water orders.',
      importance: Importance.max,
      playSound: true,
    );
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  }

  Future<void> showOrderAlarm({
    required int id,
    required String orderId,
    required String title,
    required String body,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      AppConstants.alarmChannelId,
      'Incoming Order Alarms',
      importance: Importance.max,
      priority: Priority.max,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
      ongoing: true,
      autoCancel: false,
    );
    await _plugin.show(
      id,
      title,
      body,
      const NotificationDetails(android: androidDetails),
      payload: '${AppConstants.alarmPayloadPrefix}$orderId',
    );
  }

  Future<void> cancel(int id) => _plugin.cancel(id);
}
