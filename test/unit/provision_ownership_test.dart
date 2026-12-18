import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/core/services/account_provision_service.dart';

void main() {
  group('AccountProvisionService.isOwnedByAnotherPlant (BUG-02)', () {
    test('profile of a different plant is detected', () {
      expect(
        AccountProvisionService.isOwnedByAnotherPlant({'role': 'customer', 'vendorId': 'plantA'}, 'plantB'),
        isTrue,
      );
    });

    test('profile of the same plant may be updated', () {
      expect(
        AccountProvisionService.isOwnedByAnotherPlant({'role': 'customer', 'vendorId': 'plantA'}, 'plantA'),
        isFalse,
      );
    });

    test('missing profile is free to create', () {
      expect(AccountProvisionService.isOwnedByAnotherPlant(null, 'plantA'), isFalse);
    });

    test('profile without vendorId is treated as unowned', () {
      expect(AccountProvisionService.isOwnedByAnotherPlant({'role': 'customer'}, 'plantA'), isFalse);
      expect(AccountProvisionService.isOwnedByAnotherPlant({'vendorId': ''}, 'plantA'), isFalse);
    });

    test('non-map value is ignored', () {
      expect(AccountProvisionService.isOwnedByAnotherPlant('garbage', 'plantA'), isFalse);
    });

    test('error message tells the vendor what to do', () {
      expect(AccountProvisionService.phoneInOtherPlantMessage, contains('another plant'));
    });
  });
}
