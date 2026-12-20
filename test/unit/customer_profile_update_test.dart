import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/data/models/customer_model.dart';
import 'package:waterflow_business/data/repositories/demo_water_repository.dart';
import 'package:waterflow_business/data/repositories/firebase_water_repository.dart';

void main() {
  group('Step 1: customer edit must not overwrite live balances', () {
    test('customerProfileUpdateMap never contains dueAmount or jarBalances', () {
      const c = CustomerModel(
        id: 'c1',
        name: 'Ravi',
        phone: '9876543210',
        address: 'Main Road',
        qrCodeId: 'QR1',
        dueAmount: 999,
        jarBalances: {'jar_20l': 3},
      );
      final map = FirebaseWaterRepository.customerProfileUpdateMap(c);
      expect(map.containsKey('dueAmount'), isFalse);
      expect(map.containsKey('jarBalances'), isFalse);
      expect(map['name'], 'Ravi');
      expect(map['phone'], '9876543210');
      expect(map['address'], 'Main Road');
    });

    test('cleared GPS location is sent as null so RTDB removes it', () {
      const c = CustomerModel(
        id: 'c1',
        name: 'Ravi',
        phone: '9876543210',
        address: 'Main Road',
        qrCodeId: 'QR1',
      );
      final map = FirebaseWaterRepository.customerProfileUpdateMap(c);
      expect(map.containsKey('lat'), isTrue);
      expect(map['lat'], isNull);
      expect(map['lng'], isNull);
    });

    test('stale edit keeps the newer due and jar balances (demo repo)', () async {
      final repo = DemoWaterRepository();
      final customers = await repo.getCustomers();
      final stale = customers.first; // what the edit form loaded

      // A delivery is recorded meanwhile -> live balances change.
      await repo.saveCustomer(stale.copyWith(
        dueAmount: 750,
        jarBalances: {'jar_20l': 7},
      ));

      // The user saves the stale form with a changed name.
      await repo.updateCustomerProfile(stale.copyWith(name: 'New Name'));

      final after = await repo.getCustomerById(stale.id);
      expect(after, isNotNull);
      expect(after!.name, 'New Name');
      expect(after.dueAmount, 750);
      expect(after.jarBalances['jar_20l'], 7);
    });
  });
}
