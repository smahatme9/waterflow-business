import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../data/models/enums.dart';
import '../../data/models/order_model.dart';
import '../constants/app_constants.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  void Function(String payload)? onAlarmTriggered;

  /// Parses an order ID from a notification alarm payload (`order_alarm:<id>`),
  /// returning `null` for non-alarm or empty payloads (BUG-15).
  static String? parseAlarmOrderId(String? payload) {
    if (payload == null || !payload.startsWith(AppConstants.alarmPayloadPrefix)) {
      return null;
    }
    final orderId = payload.substring(AppConstants.alarmPayloadPrefix.length).trim();
    return orderId.isEmpty ? null : orderId;
  }

  /// Stable, non-negative notification id for an order, so the same alarm
  /// notification can be shown and later cancelled.
  static int notificationIdFor(String orderId) => orderId.hashCode & 0x7fffffff;

  /// Decides whether an incoming RTDB order event should trigger an order alarm
  /// on this device: only for Vendor/Staff, only for new pending orders created
  /// after the listener attached, and never twice for the same order ID (BUG-15).
  static bool shouldTriggerOrderAlarm({
    required UserRole role,
    required OrderModel order,
    required int listeningSinceMs,
    required Set<String> seenOrderIds,
  }) {
    if (role != UserRole.vendor && role != UserRole.staff) return false;
    if (order.status != OrderStatus.pending) return false;
    if (order.id.trim().isEmpty) return false;
    if (order.createdAt < listeningSinceMs) return false;
    if (seenOrderIds.contains(order.id)) return false;
    return true;
  }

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

  /// Asks for the Android 13+ notification permission. On older Android
  /// versions (or other platforms) this does nothing. The OS only shows the
  /// dialog when the permission is still undecided, so calling it again is safe.
  Future<bool> requestPermissions() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? false;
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
      // Swipe-able and auto-cancelled on tap, so it can never get stuck in
      // the tray if the user leaves the alarm screen without choosing.
      ongoing: false,
      autoCancel: true,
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
