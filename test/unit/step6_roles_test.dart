import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/data/models/enums.dart';

void main() {
  group('Step 6: UserRole.fromKey', () {
    test('known keys map to their role', () {
      expect(UserRole.fromKey('admin'), UserRole.admin);
      expect(UserRole.fromKey('vendor'), UserRole.vendor);
      expect(UserRole.fromKey('staff'), UserRole.staff);
      expect(UserRole.fromKey('customer'), UserRole.customer);
    });

    test('missing or unknown role falls back to the least privileged role', () {
      expect(UserRole.fromKey(null), UserRole.customer);
      expect(UserRole.fromKey(''), UserRole.customer);
      expect(UserRole.fromKey('superuser'), UserRole.customer);
    });
  });
}
