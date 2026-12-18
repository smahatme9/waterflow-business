import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/core/services/notification_service.dart';
import 'package:waterflow_business/data/models/customer_model.dart';
import 'package:waterflow_business/data/models/delivery_model.dart';
import 'package:waterflow_business/data/models/enums.dart';
import 'package:waterflow_business/data/models/order_model.dart';
import 'package:waterflow_business/data/models/vehicle_load_model.dart';
import 'package:waterflow_business/data/repositories/demo_water_repository.dart';
import 'package:waterflow_business/data/repositories/firebase_water_repository.dart';
import 'package:waterflow_business/features/dashboard/dashboard_screen.dart';
import 'package:waterflow_business/features/inventory/inventory_screen.dart';

void main() {
  group('BUG-09 vehicle load counter & SKU edit validation', () {
    test('computeStockOnVehicle nets loads and unloads separately from stockInUse', () {
      const logs = [
        VehicleLoadModel(
          id: 'v1',
          staffId: 's1',
          staffName: 'Raju',
          productId: 'jar_20l',
          productName: '20L Jar',
          quantity: 30,
          isLoad: true,
          timestamp: 1000,
        ),
        VehicleLoadModel(
          id: 'v2',
          staffId: 's1',
          staffName: 'Raju',
          productId: 'jar_20l',
          productName: '20L Jar',
          quantity: 12,
          isLoad: false,
          timestamp: 2000,
        ),
        VehicleLoadModel(
          id: 'v3',
          staffId: 's1',
          staffName: 'Raju',
          productId: 'cool_20l',
          productName: 'Cool Jar',
          quantity: 5,
          isLoad: false,
          timestamp: 3000,
        ),
      ];
      final onVehicle = InventoryScreen.computeStockOnVehicle(logs);
      expect(onVehicle['jar_20l'], 18);
      expect(onVehicle['cool_20l'], 0); // floored at 0
    });

    test('validateSkuEdit enforces valid price, stockTotal, stockInUse, and stockDamaged bounds', () {
      expect(
        InventoryScreen.validateSkuEdit(unitPrice: 35, stockTotal: 100, stockInUse: 20, stockDamaged: 5),
        isNull,
      );
      expect(
        InventoryScreen.validateSkuEdit(unitPrice: 35, stockTotal: 100, stockInUse: 95, stockDamaged: 5),
        isNull,
      );
      expect(
        InventoryScreen.validateSkuEdit(unitPrice: -1, stockTotal: 100, stockInUse: 10, stockDamaged: 5),
        isNotNull,
      );
      expect(
        InventoryScreen.validateSkuEdit(unitPrice: 35, stockTotal: 10, stockInUse: 0, stockDamaged: 12),
        isNotNull,
      );
      expect(
        InventoryScreen.validateSkuEdit(unitPrice: null, stockTotal: 100, stockInUse: 0, stockDamaged: 0),
        isNotNull,
      );
      expect(
        InventoryScreen.validateSkuEdit(unitPrice: 35, stockTotal: 100, stockInUse: null, stockDamaged: 0),
        isNotNull,
      );
      expect(
        InventoryScreen.validateSkuEdit(unitPrice: 35, stockTotal: 100, stockInUse: -1, stockDamaged: 0),
        isNotNull,
      );
      expect(
        InventoryScreen.validateSkuEdit(unitPrice: 35, stockTotal: 100, stockInUse: 96, stockDamaged: 5),
        isNotNull,
      );
    });

    test('productEditUpdateMap writes only edited SKU fields and omits stockInUse unless changed (BUG-E0-2)', () {
      final withoutInUse = FirebaseWaterRepository.productEditUpdateMap(
        unitPrice: 40,
        stockTotal: 120,
        stockDamaged: 3,
      );
      expect(withoutInUse, {'unitPrice': 40.0, 'stockTotal': 120, 'stockDamaged': 3});
      expect(withoutInUse.containsKey('stockInUse'), isFalse);
      expect(withoutInUse.containsKey('name'), isFalse);
      expect(withoutInUse.containsKey('skuType'), isFalse);

      final withInUse = FirebaseWaterRepository.productEditUpdateMap(
        unitPrice: 40,
        stockTotal: 120,
        stockDamaged: 3,
        stockInUse: 12,
      );
      expect(withInUse, {
        'unitPrice': 40.0,
        'stockTotal': 120,
        'stockDamaged': 3,
        'stockInUse': 12,
      });
    });

    test('DemoWaterRepository.updateProductFields updates partial SKU fields cleanly (BUG-E0-2)', () async {
      final repo = DemoWaterRepository();
      final before = (await repo.getProducts()).first;
      await repo.updateProductFields(
        before.id,
        unitPrice: before.unitPrice + 5,
        stockTotal: before.stockTotal + 10,
        stockDamaged: 2,
      );
      final afterPriceOnly = (await repo.getProducts()).firstWhere((p) => p.id == before.id);
      expect(afterPriceOnly.unitPrice, before.unitPrice + 5);
      expect(afterPriceOnly.stockTotal, before.stockTotal + 10);
      expect(afterPriceOnly.stockDamaged, 2);
      expect(afterPriceOnly.stockInUse, before.stockInUse);

      await repo.updateProductFields(
        before.id,
        unitPrice: before.unitPrice + 5,
        stockTotal: before.stockTotal + 10,
        stockDamaged: 2,
        stockInUse: 7,
      );
      final afterInUse = (await repo.getProducts()).firstWhere((p) => p.id == before.id);
      expect(afterInUse.stockInUse, 7);
    });
  });

  group('BUG-10 transactional RTDB helpers for delivery record & revert', () {
    const delivery = DeliveryModel(
      id: 'd_tx',
      customerId: 'c1',
      customerName: 'Test',
      staffId: 's1',
      dateKey: '2026-12-18',
      items: [
        DeliveryItem(productId: 'jar_20l', productName: '20L Jar', delivered: 3, emptyReturned: 1, rate: 30),
      ],
      amountPaid: 40,
      paymentMode: PaymentMode.cash,
      timestamp: 1000,
    );

    test('applyDeliveryToCustomerMap applies and reverts invertibly (including null fields)', () {
      final initial = <String, dynamic>{
        'id': 'c1',
        'dueAmount': 10,
        'jarBalances': {'jar_20l': 2},
      };
      final after = FirebaseWaterRepository.applyDeliveryToCustomerMap(initial, delivery);
      expect(after['dueAmount'], 60.0); // 10 + (90 - 40)
      expect((after['jarBalances'] as Map)['jar_20l'], 4); // 2 + 3 - 1

      final reverted = FirebaseWaterRepository.applyDeliveryToCustomerMap(after, delivery, revert: true);
      expect(reverted['dueAmount'], 10.0);
      expect((reverted['jarBalances'] as Map)['jar_20l'], 2);
    });

    test('applyDeliveryItemToProductMap updates and reverts stockInUse safely', () {
      final prod = <String, dynamic>{'id': 'jar_20l', 'stockTotal': 50, 'stockInUse': 10};
      final after = FirebaseWaterRepository.applyDeliveryItemToProductMap(prod, delivery.items.first);
      expect(after['stockInUse'], 12);

      final reverted = FirebaseWaterRepository.applyDeliveryItemToProductMap(
        after,
        delivery.items.first,
        revert: true,
      );
      expect(reverted['stockInUse'], 10);
    });
  });

  group('BUG-14 staff dashboard scoping', () {
    test('filterStaffData scopes deliveries by staffId and splits assigned vs unassigned pending orders', () {
      const dMine = DeliveryModel(
        id: 'd1',
        customerId: 'c1',
        customerName: 'A',
        staffId: 'staff_1',
        dateKey: '2026-12-18',
        items: [DeliveryItem(productId: 'jar_20l', productName: 'Jar', delivered: 4, emptyReturned: 2, rate: 30)],
        amountPaid: 0,
        paymentMode: PaymentMode.credit,
        timestamp: 1000,
      );
      const dOther = DeliveryModel(
        id: 'd2',
        customerId: 'c2',
        customerName: 'B',
        staffId: 'staff_2',
        dateKey: '2026-12-18',
        items: [DeliveryItem(productId: 'jar_20l', productName: 'Jar', delivered: 10, emptyReturned: 10, rate: 30)],
        amountPaid: 0,
        paymentMode: PaymentMode.credit,
        timestamp: 2000,
      );
      const oAssignedMine = OrderModel(
        id: 'o1',
        customerId: 'c1',
        customerName: 'A',
        customerPhone: '9999999999',
        productId: 'jar_20l',
        productName: 'Jar',
        quantity: 2,
        status: OrderStatus.assigned,
        assignedStaffId: 'staff_1',
        scheduledAt: 1000,
        createdAt: 1000,
      );
      const oAssignedOther = OrderModel(
        id: 'o2',
        customerId: 'c2',
        customerName: 'B',
        customerPhone: '9999999998',
        productId: 'jar_20l',
        productName: 'Jar',
        quantity: 3,
        status: OrderStatus.assigned,
        assignedStaffId: 'staff_2',
        scheduledAt: 1000,
        createdAt: 1000,
      );
      const oUnassignedPending = OrderModel(
        id: 'o3',
        customerId: 'c3',
        customerName: 'C',
        customerPhone: '9999999997',
        productId: 'jar_20l',
        productName: 'Jar',
        quantity: 1,
        status: OrderStatus.pending,
        assignedStaffId: '',
        scheduledAt: 1000,
        createdAt: 1000,
      );
      const oDeliveredMine = OrderModel(
        id: 'o4',
        customerId: 'c1',
        customerName: 'A',
        customerPhone: '9999999999',
        productId: 'jar_20l',
        productName: 'Jar',
        quantity: 1,
        status: OrderStatus.delivered,
        assignedStaffId: 'staff_1',
        scheduledAt: 1000,
        createdAt: 1000,
      );

      final result = DashboardScreen.filterStaffData(
        todayDeliveries: const [dMine, dOther],
        orders: const [oAssignedMine, oAssignedOther, oUnassignedPending, oDeliveredMine],
        staffRefId: 'staff_1',
      );
      expect(result.myDeliveries.map((d) => d.id).toList(), ['d1']);
      expect(result.myAssignedOrders.map((o) => o.id).toList(), ['o1']);
      expect(result.unassignedPendingOrders.map((o) => o.id).toList(), ['o3']);

      // Empty staffRefId must never falsely claim unassigned orders as assigned.
      final emptyResult = DashboardScreen.filterStaffData(
        todayDeliveries: const [dMine],
        orders: const [oUnassignedPending],
        staffRefId: '',
      );
      expect(emptyResult.myDeliveries, isEmpty);
      expect(emptyResult.myAssignedOrders, isEmpty);
      expect(emptyResult.unassignedPendingOrders.map((o) => o.id).toList(), ['o3']);
    });
  });

  group('BUG-15 alarm routing & Vendor/Staff-only order alarm gating', () {
    test('parseAlarmOrderId extracts orderId and ignores invalid payloads', () {
      expect(NotificationService.parseAlarmOrderId('order_alarm:ord_42'), 'ord_42');
      expect(NotificationService.parseAlarmOrderId('order_alarm:   '), isNull);
      expect(NotificationService.parseAlarmOrderId('other:ord_42'), isNull);
      expect(NotificationService.parseAlarmOrderId(null), isNull);
    });

    test('shouldTriggerOrderAlarm fires only for Vendor/Staff on new unseen pending orders', () {
      const order = OrderModel(
        id: 'ord_new',
        customerId: 'c1',
        customerName: 'Customer',
        customerPhone: '9999999999',
        productId: 'jar_20l',
        productName: '20L Jar',
        quantity: 2,
        status: OrderStatus.pending,
        scheduledAt: 5000,
        createdAt: 5000,
      );

      expect(
        NotificationService.shouldTriggerOrderAlarm(
          role: UserRole.vendor,
          order: order,
          listeningSinceMs: 4000,
          seenOrderIds: const {},
        ),
        isTrue,
      );
      expect(
        NotificationService.shouldTriggerOrderAlarm(
          role: UserRole.staff,
          order: order,
          listeningSinceMs: 4000,
          seenOrderIds: const {},
        ),
        isTrue,
      );
      // Never fire on customer or admin devices
      expect(
        NotificationService.shouldTriggerOrderAlarm(
          role: UserRole.customer,
          order: order,
          listeningSinceMs: 4000,
          seenOrderIds: const {},
        ),
        isFalse,
      );
      expect(
        NotificationService.shouldTriggerOrderAlarm(
          role: UserRole.admin,
          order: order,
          listeningSinceMs: 4000,
          seenOrderIds: const {},
        ),
        isFalse,
      );
      // Never fire for historical orders or duplicates or non-pending
      expect(
        NotificationService.shouldTriggerOrderAlarm(
          role: UserRole.vendor,
          order: order,
          listeningSinceMs: 6000,
          seenOrderIds: const {},
        ),
        isFalse,
      );
      expect(
        NotificationService.shouldTriggerOrderAlarm(
          role: UserRole.vendor,
          order: order,
          listeningSinceMs: 4000,
          seenOrderIds: const {'ord_new'},
        ),
        isFalse,
      );
      expect(
        NotificationService.shouldTriggerOrderAlarm(
          role: UserRole.vendor,
          order: order.copyWith(status: OrderStatus.delivered),
          listeningSinceMs: 4000,
          seenOrderIds: const {},
        ),
        isFalse,
      );
    });
  });

  group('BUG-19 null-safe & malformed RTDB payload parsing', () {
    test('extractValidMapEntries skips null and scalar corrupt RTDB entries', () {
      final raw = <dynamic, dynamic>{
        'good_1': {'name': 'Item 1'},
        'corrupt_null': null,
        'corrupt_string': 'bad_scalar',
        'corrupt_num': 123,
        'good_2': {'name': 'Item 2'},
      };
      final valid = FirebaseWaterRepository.extractValidMapEntries(raw);
      expect(valid.map((e) => e.key).toList(), ['good_1', 'good_2']);
      expect(FirebaseWaterRepository.extractValidMapEntries('not_a_map'), isEmpty);
    });

    test('CustomerModel.fromJson handles null/non-num jarBalances & customRates safely', () {
      final c = CustomerModel.fromJson('c_null', {
        'name': 'Safe Customer',
        'jarBalances': {'jar_20l': null, 'cool_20l': 3, 'bad': 'oops'},
        'customRates': {'jar_20l': null, 'cool_20l': 35.5, 'bad': 'nan'},
      });
      expect(c.jarBalances['jar_20l'], 0);
      expect(c.jarBalances['cool_20l'], 3);
      expect(c.jarBalances['bad'], 0);
      expect(c.customRates['jar_20l'], 0.0);
      expect(c.customRates['cool_20l'], 35.5);
      expect(c.customRates['bad'], 0.0);
    });

    test('DeliveryModel.fromJson normalizes items from both sparse List and Map', () {
      final fromSparseList = DeliveryModel.fromJson('d_list', {
        'customerId': 'c1',
        'items': [
          null,
          {'productId': 'jar_20l', 'productName': '20L Jar', 'delivered': 2, 'emptyReturned': 1, 'rate': 30},
          'corrupt',
        ],
      });
      expect(fromSparseList.items.length, 1);
      expect(fromSparseList.items.first.productId, 'jar_20l');

      final fromMap = DeliveryModel.fromJson('d_map', {
        'customerId': 'c1',
        'items': {
          '1': {'productId': 'cool_20l', 'productName': 'Cool Jar', 'delivered': 1, 'emptyReturned': 0, 'rate': 40},
          '0': {'productId': 'jar_20l', 'productName': '20L Jar', 'delivered': 2, 'emptyReturned': 2, 'rate': 25},
          '2': null,
        },
      });
      expect(fromMap.items.length, 2);
      expect(fromMap.items[0].productId, 'jar_20l');
      expect(fromMap.items[1].productId, 'cool_20l');
    });
  });
}
