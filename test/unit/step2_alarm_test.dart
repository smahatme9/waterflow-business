import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/core/services/notification_service.dart';

void main() {
  group('Step 2: alarm notification id', () {
    test('notificationIdFor is stable and never negative', () {
      final a = NotificationService.notificationIdFor('ord_1700000000000');
      final b = NotificationService.notificationIdFor('ord_1700000000000');
      expect(a, b);
      expect(a, greaterThanOrEqualTo(0));
      expect(NotificationService.notificationIdFor('some-other-order'),
          greaterThanOrEqualTo(0));
    });
  });
}
