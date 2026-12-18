import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/core/utils/phone_validator.dart';
import 'package:waterflow_business/data/models/app_config_model.dart';
import 'package:waterflow_business/data/models/customer_model.dart';
import 'package:waterflow_business/data/models/enums.dart';
import 'package:waterflow_business/data/models/staff_model.dart';
import 'package:waterflow_business/data/models/user_profile_model.dart';
import 'package:waterflow_business/data/repositories/demo_water_repository.dart';
import 'package:waterflow_business/data/repositories/firebase_water_repository.dart';

void main() {
  group('BUG-05: getVendorOrNull returns null for deleted vendor', () {
    test('DemoWaterRepository.getVendorOrNull returns vendor then null after delete', () async {
      final repo = DemoWaterRepository();
      final existing = await repo.getVendorOrNull();
      expect(existing, isNotNull);
      expect(existing!.id, repo.vendorId);

      await repo.deleteVendor(repo.vendorId);
      final afterDelete = await repo.getVendorOrNull();
      expect(afterDelete, isNull);
    });
  });

  group('BUG-08: PhoneValidator plant-wide duplicate checks', () {
    final staff = [
      const StaffModel(id: 's1', name: 'Raju', phone: '+91 98765 43210'),
    ];
    final customers = [
      const CustomerModel(
        id: 'c1',
        name: 'Shyam',
        phone: '9123456789',
        address: 'Main Rd',
        qrCodeId: 'WF-c1',
      ),
    ];

    test('last10Digits strips formatting and country code', () {
      expect(PhoneValidator.last10Digits('+91 98765-43210'), '9876543210');
      expect(PhoneValidator.last10Digits('09123456789'), '9123456789');
      expect(PhoneValidator.last10Digits('12345'), '12345');
    });

    test('detects duplicate against staff', () {
      final err = PhoneValidator.findPlantDuplicate(
        phone: '9876543210',
        staffList: staff,
        customerList: customers,
      );
      expect(err, contains('Raju'));
      expect(err, contains('staff'));
    });

    test('detects duplicate against customer', () {
      final err = PhoneValidator.findPlantDuplicate(
        phone: '+919123456789',
        staffList: staff,
        customerList: customers,
      );
      expect(err, contains('Shyam'));
      expect(err, contains('customer'));
    });

    test('allows same phone when excluded by id', () {
      expect(
        PhoneValidator.findPlantDuplicate(
          phone: '9876543210',
          staffList: staff,
          customerList: customers,
          excludeStaffId: 's1',
        ),
        isNull,
      );
      expect(
        PhoneValidator.findPlantDuplicate(
          phone: '9123456789',
          staffList: staff,
          customerList: customers,
          excludeCustomerId: 'c1',
        ),
        isNull,
      );
    });

    test('returns null for unique 10-digit phone or short input', () {
      expect(
        PhoneValidator.findPlantDuplicate(
          phone: '9000000001',
          staffList: staff,
          customerList: customers,
        ),
        isNull,
      );
      expect(
        PhoneValidator.findPlantDuplicate(
          phone: '12345',
          staffList: staff,
          customerList: customers,
        ),
        isNull,
      );
    });
  });

  group('BUG-17: vendor cascade delete updates & extractAuthUids', () {
    test('vendorCascadeDeleteUpdates nulls all 12 subtrees, users, and usedPhones', () {
      final updates = FirebaseWaterRepository.vendorCascadeDeleteUpdates(
        targetVendorId: 'vA',
        userUids: const ['u_staff1', 'u_cust1', 'vA', '  ', 'u_staff1'],
        normalizedPhone: '919876543210',
      );

      for (final tree in FirebaseWaterRepository.vendorSubtrees) {
        expect(updates.containsKey('$tree/vA'), isTrue, reason: 'Missing $tree/vA');
        expect(updates['$tree/vA'], isNull);
      }
      expect(updates['users/vA'], isNull);
      expect(updates['users/u_staff1'], isNull);
      expect(updates['users/u_cust1'], isNull);
      expect(updates['usedPhones/919876543210'], isNull);
      expect(updates.length, FirebaseWaterRepository.vendorSubtrees.length + 3 + 1);
    });

    test('extractAuthUids ignores missing/blank/non-map entries', () {
      final uids = FirebaseWaterRepository.extractAuthUids({
        's1': {'name': 'A', 'authUid': 'uid_1'},
        's2': {'name': 'B', 'authUid': '  '},
        's3': {'name': 'C'},
        'bad': 'not_a_map',
      });
      expect(uids, {'uid_1'});
      expect(FirebaseWaterRepository.extractAuthUids(null), isEmpty);
    });

    test('DemoWaterRepository.deleteVendor removes linked users and plant data', () async {
      final repo = DemoWaterRepository();
      await repo.saveUserProfile(
        UserProfileModel(
          uid: 'u_linked_staff',
          role: UserRole.staff,
          vendorId: repo.vendorId,
          refId: 's1',
          phone: '9876543210',
        ),
      );
      await repo.saveUserProfile(
        const UserProfileModel(
          uid: 'u_other_plant',
          role: UserRole.customer,
          vendorId: 'other_vendor',
          refId: 'c9',
          phone: '9000000009',
        ),
      );

      await repo.deleteVendor(repo.vendorId);
      expect(await repo.getUserProfile('u_linked_staff'), isNull);
      expect(await repo.getUserProfile('u_other_plant'), isNotNull);
      expect(await repo.getCustomers(), isEmpty);
      expect(await repo.getStaff(), isEmpty);
      expect(await repo.getDeliveries(), isEmpty);
      expect(await repo.getOrders(), isEmpty);
      expect(await repo.getBills(), isEmpty);
    });
  });

  group('BUG-17: AppConfigModel.blockReasonFor', () {
    test('never blocks admin even during maintenance and outdated version', () {
      const cfg = AppConfigModel(maintenanceMode: true, minVersionCode: 99);
      expect(cfg.blockReasonFor(role: UserRole.admin, currentVersionCode: 1), isNull);
    });

    test('blocks non-admin roles during maintenanceMode', () {
      const cfg = AppConfigModel(maintenanceMode: true, minVersionCode: 1);
      for (final role in [UserRole.vendor, UserRole.staff, UserRole.customer]) {
        expect(cfg.blockReasonFor(role: role, currentVersionCode: 1), 'maintenance');
      }
    });

    test('blocks non-admin roles when minVersionCode exceeds current version', () {
      const cfg = AppConfigModel(maintenanceMode: false, minVersionCode: 3);
      for (final role in [UserRole.vendor, UserRole.staff, UserRole.customer]) {
        expect(cfg.blockReasonFor(role: role, currentVersionCode: 2), 'update');
        expect(cfg.blockReasonFor(role: role, currentVersionCode: 3), isNull);
      }
    });

    test('allows access when maintenanceMode is false and version is current', () {
      const cfg = AppConfigModel(maintenanceMode: false, minVersionCode: 1);
      expect(cfg.blockReasonFor(role: UserRole.vendor, currentVersionCode: 1), isNull);
    });
  });
}
