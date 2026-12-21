import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/core/router/app_router.dart';
import 'package:waterflow_business/core/utils/balance_calculator.dart';
import 'package:waterflow_business/data/models/bill_model.dart';
import 'package:waterflow_business/data/models/delivery_model.dart';
import 'package:waterflow_business/data/models/enums.dart';
import 'package:waterflow_business/data/repositories/demo_water_repository.dart';
import 'package:waterflow_business/data/repositories/firebase_water_repository.dart';

/// In-memory fake RTDB backend for testing cold-cache `null` first-pass
/// transactions, rollback on partial failure, mirror delete error surfacing,
/// and single-call atomic multi-path updates (V9-E1a).
class _FakeRtdbOps implements RtdbOps {
  final Map<String, Object?> _tree = {};
  final List<Map<String, Object?>> updateRootCalls = [];

  /// When true, `runTransaction` invokes the handler with `null` on pass 1
  /// (simulating a cold local RTDB cache) and retries with real server data
  /// on pass 2 if pass 1 did not abort.
  bool simulateColdCacheFirstPass = true;

  /// Optional fault injectors keyed by exact path or prefix.
  String? failTransactionOnPath;
  String? failRemoveOnPath;
  bool failUpdateRoot = false;

  /// Runs at the start of `updateRoot`, to simulate another device changing
  /// data between a read and the write that follows it.
  void Function()? beforeUpdateRoot;

  void seed(String path, Object? value) {
    _writePath(path, _deepCopy(value));
  }

  Object? read(String path) => _deepCopy(_readPath(path));

  Object? _readPath(String path) {
    final parts = path.split('/').where((p) => p.isNotEmpty).toList();
    Object? cur = _tree;
    for (final p in parts) {
      if (cur is Map && cur.containsKey(p)) {
        cur = cur[p];
      } else {
        return null;
      }
    }
    return cur;
  }

  void _writePath(String path, Object? value) {
    final parts = path.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return;
    Map<String, Object?> cur = _tree;
    for (var i = 0; i < parts.length - 1; i++) {
      final seg = parts[i];
      final next = cur[seg];
      if (next is Map<String, Object?>) {
        cur = next;
      } else if (next is Map) {
        final converted = Map<String, Object?>.fromEntries(
          next.entries.map((e) => MapEntry(e.key.toString(), e.value)),
        );
        cur[seg] = converted;
        cur = converted;
      } else {
        final created = <String, Object?>{};
        cur[seg] = created;
        cur = created;
      }
    }
    if (value == null) {
      cur.remove(parts.last);
    } else {
      cur[parts.last] = value;
    }
  }

  Object? _deepCopy(Object? v) {
    if (v is Map) {
      return Map<String, Object?>.fromEntries(
        v.entries.map((e) => MapEntry(e.key.toString(), _deepCopy(e.value))),
      );
    }
    if (v is List) {
      return v.map(_deepCopy).toList();
    }
    return v;
  }

  @override
  Future<Object?> getPath(String path) async => read(path);

  @override
  Future<void> updateRoot(Map<String, Object?> updates) async {
    if (failUpdateRoot) {
      throw StateError('Simulated network drop during atomic updateRoot');
    }
    beforeUpdateRoot?.call();
    updateRootCalls.add(Map<String, Object?>.from(updates));
    for (final entry in updates.entries) {
      final v = entry.value;
      if (v is RtdbIncrement) {
        // Server-side add: applied to whatever is stored right now.
        final cur = _readPath(entry.key);
        final base = cur is num ? cur.toDouble() : 0.0;
        _writePath(entry.key, base + v.delta);
      } else {
        _writePath(entry.key, _deepCopy(v));
      }
    }
  }

  @override
  Future<void> removePath(String path) async {
    if (failRemoveOnPath != null && path == failRemoveOnPath) {
      throw StateError('Simulated mirror delete failure at $path');
    }
    _writePath(path, null);
  }

  @override
  Future<RtdbTxResult> runTransaction(
    String path,
    RtdbTxStep Function(Object? currentData) handler,
  ) async {
    if (failTransactionOnPath != null && path == failTransactionOnPath) {
      throw StateError('Simulated transaction failure at $path');
    }

    final serverValue = read(path);

    if (simulateColdCacheFirstPass) {
      // Pass 1: cold local cache returns null.
      final firstStep = handler(null);
      if (firstStep.aborted) {
        return RtdbTxResult(committed: false, value: serverValue);
      }
      // If server also has null, CAS matches and commits without retry.
      if (serverValue == null) {
        _writePath(path, _deepCopy(firstStep.value));
        return RtdbTxResult(committed: true, value: _deepCopy(firstStep.value));
      }
      // Server had real data -> datastale -> retry Pass 2 with real server data.
    }

    final secondStep = handler(serverValue);
    if (secondStep.aborted) {
      return RtdbTxResult(committed: false, value: serverValue);
    }
    _writePath(path, _deepCopy(secondStep.value));
    return RtdbTxResult(committed: true, value: _deepCopy(secondStep.value));
  }
}

void main() {
  const sampleDelivery = DeliveryModel(
    id: 'del_100',
    customerId: 'cust_1',
    customerName: 'Anju',
    staffId: 'staff_1',
    dateKey: '2026-12-19',
    items: [
      DeliveryItem(
        productId: 'jar_20l',
        productName: '20L Jar',
        delivered: 3,
        emptyReturned: 1,
        rate: 30,
      ),
    ],
    amountPaid: 20,
    paymentMode: PaymentMode.cash,
    timestamp: 1000,
  );

  group('V9-E1a(1 & 2): RTDB transaction hardening, rollback, and mirror errors', () {
    test('recordDelivery tolerates cold-cache null first pass and updates customer + product', () async {
      final fake = _FakeRtdbOps()..simulateColdCacheFirstPass = true;
      fake.seed('customers/v1/cust_1', {
        'name': 'Anju',
        'dueAmount': 100.0,
        'jarBalances': {'jar_20l': 2},
      });
      fake.seed('products/v1/jar_20l', {
        'name': '20L Jar',
        'stockTotal': 50,
        'stockInUse': 10,
      });

      final repo = FirebaseWaterRepository.forTesting(vendorId: 'v1', ops: fake);
      await repo.recordDelivery(sampleDelivery);

      expect(fake.read('deliveries/v1/2026-12-19/del_100'), isA<Map>());
      expect(fake.read('customerDeliveries/v1/cust_1/2026-12-19/del_100'), isA<Map>());
      final cust = fake.read('customers/v1/cust_1') as Map;
      expect(cust['dueAmount'], 170.0); // 100 + (90 - 20)
      expect((cust['jarBalances'] as Map)['jar_20l'], 4); // 2 + 3 - 1
      final prod = fake.read('products/v1/jar_20l') as Map;
      expect(prod['stockInUse'], 12); // 10 + 3 - 1
    });

    test('recordDelivery rolls back delivery, mirror, customer, and prior product on partial failure', () async {
      final fake = _FakeRtdbOps()..simulateColdCacheFirstPass = true;
      fake.seed('customers/v1/cust_1', {
        'name': 'Anju',
        'dueAmount': 100.0,
        'jarBalances': {'jar_20l': 2, 'cool_20l': 1},
      });
      fake.seed('products/v1/jar_20l', {
        'name': '20L Jar',
        'stockTotal': 50,
        'stockInUse': 10,
      });
      fake.seed('products/v1/cool_20l', {
        'name': 'Cool Jar',
        'stockTotal': 30,
        'stockInUse': 5,
      });
      fake.failTransactionOnPath = 'products/v1/cool_20l';

      const multiItemDelivery = DeliveryModel(
        id: 'del_rollback',
        customerId: 'cust_1',
        customerName: 'Anju',
        staffId: 'staff_1',
        dateKey: '2026-12-19',
        items: [
          DeliveryItem(productId: 'jar_20l', productName: '20L Jar', delivered: 2, emptyReturned: 0, rate: 30),
          DeliveryItem(productId: 'cool_20l', productName: 'Cool Jar', delivered: 1, emptyReturned: 0, rate: 40),
        ],
        amountPaid: 0,
        paymentMode: PaymentMode.credit,
        timestamp: 2000,
      );

      final repo = FirebaseWaterRepository.forTesting(vendorId: 'v1', ops: fake);
      await expectLater(
        () => repo.recordDelivery(multiItemDelivery),
        throwsA(isA<StateError>()),
      );

      // Everything must be rolled back to its exact original state.
      expect(fake.read('deliveries/v1/2026-12-19/del_rollback'), isNull);
      expect(fake.read('customerDeliveries/v1/cust_1/2026-12-19/del_rollback'), isNull);
      final cust = fake.read('customers/v1/cust_1') as Map;
      expect(cust['dueAmount'], 100.0);
      expect((cust['jarBalances'] as Map)['jar_20l'], 2);
      expect((cust['jarBalances'] as Map)['cool_20l'], 1);
      final prod1 = fake.read('products/v1/jar_20l') as Map;
      expect(prod1['stockInUse'], 10);
      final prod2 = fake.read('products/v1/cool_20l') as Map;
      expect(prod2['stockInUse'], 5);
    });

    test('deleteDelivery tolerates cold-cache null first pass and does not double-revert', () async {
      final fake = _FakeRtdbOps()..simulateColdCacheFirstPass = true;
      fake.seed('customers/v1/cust_1', {
        'name': 'Anju',
        'dueAmount': 100.0,
        'jarBalances': {'jar_20l': 2},
      });
      fake.seed('products/v1/jar_20l', {
        'name': '20L Jar',
        'stockTotal': 50,
        'stockInUse': 10,
      });

      final repo = FirebaseWaterRepository.forTesting(vendorId: 'v1', ops: fake);
      await repo.recordDelivery(sampleDelivery);
      await repo.deleteDelivery(sampleDelivery);

      expect(fake.read('deliveries/v1/2026-12-19/del_100'), isNull);
      expect(fake.read('customerDeliveries/v1/cust_1/2026-12-19/del_100'), isNull);
      final cust = fake.read('customers/v1/cust_1') as Map;
      expect(cust['dueAmount'], 100.0);
      expect((cust['jarBalances'] as Map)['jar_20l'], 2);
      final prod = fake.read('products/v1/jar_20l') as Map;
      expect(prod['stockInUse'], 10);

      // Calling deleteDelivery a second time must be a safe no-op (no double revert).
      await repo.deleteDelivery(sampleDelivery);
      final custAfterSecond = fake.read('customers/v1/cust_1') as Map;
      expect(custAfterSecond['dueAmount'], 100.0);
      expect((custAfterSecond['jarBalances'] as Map)['jar_20l'], 2);
    });

    test('deleteDelivery surfaces customerDeliveries mirror delete errors instead of swallowing', () async {
      final fake = _FakeRtdbOps()..simulateColdCacheFirstPass = true;
      fake.seed('customers/v1/cust_1', {
        'name': 'Anju',
        'dueAmount': 100.0,
        'jarBalances': {'jar_20l': 2},
      });
      fake.seed('products/v1/jar_20l', {
        'name': '20L Jar',
        'stockTotal': 50,
        'stockInUse': 10,
      });

      final repo = FirebaseWaterRepository.forTesting(vendorId: 'v1', ops: fake);
      await repo.recordDelivery(sampleDelivery);

      fake.failRemoveOnPath = 'customerDeliveries/v1/cust_1/2026-12-19/del_100';
      await expectLater(
        () => repo.deleteDelivery(sampleDelivery),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('customer mirror delete failed'),
          ),
        ),
      );

      // Customer and product balances were still reverted cleanly.
      final cust = fake.read('customers/v1/cust_1') as Map;
      expect(cust['dueAmount'], 100.0);
      final prod = fake.read('products/v1/jar_20l') as Map;
      expect(prod['stockInUse'], 10);
    });
  });

  group('V9-E1a(3): Atomic markBillPaid & Advance Credit preservation', () {
    test('BalanceCalculator.dueAfterBillSettlement preserves negative due (Advance Credit)', () {
      expect(BalanceCalculator.dueAfterBillSettlement(currentDue: -600, unpaidDelta: 700), -1300.0);
      expect(BalanceCalculator.dueAfterBillSettlement(currentDue: -600, unpaidDelta: 350), -950.0);
      expect(BalanceCalculator.dueAfterBillSettlement(currentDue: 100, unpaidDelta: 700), -600.0);
      expect(BalanceCalculator.dueAfterBillSettlement(currentDue: 100, unpaidDelta: 350), -250.0);
      expect(BalanceCalculator.dueAfterBillSettlement(currentDue: 350, unpaidDelta: 350), 0.0);
      expect(BalanceCalculator.dueAfterBillSettlement(currentDue: 100, unpaidDelta: -50), 100.0);
    });

    test('FirebaseWaterRepository.markBillPaid writes bill + customer due in one atomic update and is idempotent', () async {
      final fake = _FakeRtdbOps();
      fake.seed('customers/v1/anju', {'name': 'Anju', 'dueAmount': 100.0});
      fake.seed('bills/v1/bill_700', {
        'customerId': 'anju',
        'customerName': 'Anju',
        'periodStart': '2026-12-01',
        'periodEnd': '2026-12-19',
        'totalAmount': 700.0,
        'paidAmount': 0.0,
        'status': 'unpaid',
        'createdAt': 1000,
      });

      const bill = BillModel(
        id: 'bill_700',
        customerId: 'anju',
        customerName: 'Anju',
        periodStart: '2026-12-01',
        periodEnd: '2026-12-19',
        totalAmount: 700,
        paidAmount: 0,
        status: BillStatus.unpaid,
        createdAt: 1000,
      );

      final repo = FirebaseWaterRepository.forTesting(vendorId: 'v1', ops: fake);
      await repo.markBillPaid(bill);

      // Exactly one atomic multi-path update touching both bill and customer.
      expect(fake.updateRootCalls.length, 1);
      final call = fake.updateRootCalls.single;
      expect(call.length, 3);
      expect(call['bills/v1/bill_700/paidAmount'], 700.0);
      expect(call['bills/v1/bill_700/status'], 'paid');
      final inc = call['customers/v1/anju/dueAmount'];
      expect(inc, isA<RtdbIncrement>());
      expect((inc as RtdbIncrement).delta, -700.0);
      expect((fake.read('bills/v1/bill_700') as Map)['status'], 'paid');
      expect((fake.read('customers/v1/anju') as Map)['dueAmount'], -600.0);

      // Repeated Mark Paid must be a no-op and must not double-apply.
      await repo.markBillPaid(bill);
      expect(fake.updateRootCalls.length, 1);
      expect((fake.read('customers/v1/anju') as Map)['dueAmount'], -600.0);
    });

    test('Step 8: markBillPaid keeps a delivery recorded between its read and its write', () async {
      final fake = _FakeRtdbOps();
      fake.seed('customers/v1/anju', {'name': 'Anju', 'dueAmount': 100.0});
      fake.seed('bills/v1/bill_700', {
        'customerId': 'anju',
        'customerName': 'Anju',
        'periodStart': '2026-12-01',
        'periodEnd': '2026-12-19',
        'totalAmount': 700.0,
        'paidAmount': 0.0,
        'status': 'unpaid',
        'createdAt': 1000,
      });
      const bill = BillModel(
        id: 'bill_700',
        customerId: 'anju',
        customerName: 'Anju',
        periodStart: '2026-12-01',
        periodEnd: '2026-12-19',
        totalAmount: 700,
        paidAmount: 0,
        status: BillStatus.unpaid,
        createdAt: 1000,
      );

      // A delivery adds 50 to the due right before Mark Paid writes.
      fake.beforeUpdateRoot = () {
        final cust = fake.read('customers/v1/anju') as Map;
        fake.seed('customers/v1/anju/dueAmount', (cust['dueAmount'] as num).toDouble() + 50);
      };

      final repo = FirebaseWaterRepository.forTesting(vendorId: 'v1', ops: fake);
      await repo.markBillPaid(bill);

      // 100 + 50 (delivery) - 700 (bill) = -550. The old absolute write gave -600.
      expect((fake.read('customers/v1/anju') as Map)['dueAmount'], -550.0);
      expect((fake.read('bills/v1/bill_700') as Map)['status'], 'paid');
    });

    test('markBillPaid does not create a ghost customer when the customer was deleted', () async {
      final fake = _FakeRtdbOps();
      fake.seed('bills/v1/bill_x', {
        'customerId': 'gone',
        'customerName': 'Gone',
        'periodStart': '2026-12-01',
        'periodEnd': '2026-12-19',
        'totalAmount': 300.0,
        'paidAmount': 0.0,
        'status': 'unpaid',
        'createdAt': 1000,
      });
      const bill = BillModel(
        id: 'bill_x',
        customerId: 'gone',
        customerName: 'Gone',
        periodStart: '2026-12-01',
        periodEnd: '2026-12-19',
        totalAmount: 300,
        paidAmount: 0,
        status: BillStatus.unpaid,
        createdAt: 1000,
      );
      final repo = FirebaseWaterRepository.forTesting(vendorId: 'v1', ops: fake);
      await repo.markBillPaid(bill);

      expect((fake.read('bills/v1/bill_x') as Map)['status'], 'paid');
      expect(fake.read('customers/v1/gone'), isNull);
    });

    test('FirebaseWaterRepository.markBillPaid preserves -600 advance with 700 and 350 bills, and fails atomically', () async {
      final fake = _FakeRtdbOps();
      fake.seed('customers/v1/c_adv', {'name': 'Advance User', 'dueAmount': -600.0});
      fake.seed('bills/v1/b_700', {
        'customerId': 'c_adv',
        'customerName': 'Advance User',
        'periodStart': '2026-12-01',
        'periodEnd': '2026-12-10',
        'totalAmount': 700.0,
        'paidAmount': 0.0,
        'status': 'unpaid',
        'createdAt': 1000,
      });
      fake.seed('bills/v1/b_350', {
        'customerId': 'c_adv',
        'customerName': 'Advance User',
        'periodStart': '2026-12-11',
        'periodEnd': '2026-12-19',
        'totalAmount': 350.0,
        'paidAmount': 0.0,
        'status': 'unpaid',
        'createdAt': 2000,
      });

      final repo = FirebaseWaterRepository.forTesting(vendorId: 'v1', ops: fake);
      const bill700 = BillModel(
        id: 'b_700',
        customerId: 'c_adv',
        customerName: 'Advance User',
        periodStart: '2026-12-01',
        periodEnd: '2026-12-10',
        totalAmount: 700,
        paidAmount: 0,
        status: BillStatus.unpaid,
        createdAt: 1000,
      );
      const bill350 = BillModel(
        id: 'b_350',
        customerId: 'c_adv',
        customerName: 'Advance User',
        periodStart: '2026-12-11',
        periodEnd: '2026-12-19',
        totalAmount: 350,
        paidAmount: 0,
        status: BillStatus.unpaid,
        createdAt: 2000,
      );

      // Simulate network drop: neither bill nor customer due should change.
      fake.failUpdateRoot = true;
      await expectLater(() => repo.markBillPaid(bill700), throwsA(isA<StateError>()));
      expect((fake.read('bills/v1/b_700') as Map)['status'], 'unpaid');
      expect((fake.read('customers/v1/c_adv') as Map)['dueAmount'], -600.0);

      // Recover network: apply 700 bill (-600 -> -1300), then 350 bill (-1300 -> -1650).
      fake.failUpdateRoot = false;
      await repo.markBillPaid(bill700);
      expect((fake.read('customers/v1/c_adv') as Map)['dueAmount'], -1300.0);

      await repo.markBillPaid(bill350);
      expect((fake.read('customers/v1/c_adv') as Map)['dueAmount'], -1650.0);
    });

    test('DemoWaterRepository.markBillPaid preserves advance -600 with 700 & 350 bills, due 100, and is idempotent', () async {
      final repo = DemoWaterRepository();
      final target = (await repo.getCustomers()).first;

      // Case A: Advance -600 with bill 700 -> -1300
      await repo.saveCustomer(target.copyWith(dueAmount: -600));
      final b700 = BillModel(
        id: 'e1a_b700',
        customerId: target.id,
        customerName: target.name,
        periodStart: '2026-12-01',
        periodEnd: '2026-12-10',
        totalAmount: 700,
        paidAmount: 0,
        status: BillStatus.unpaid,
        createdAt: 1000,
      );
      await repo.saveBill(b700);
      await repo.markBillPaid(b700);
      expect((await repo.getCustomerById(target.id))?.dueAmount, -1300.0);
      // Repeated Mark Paid does not double-apply
      await repo.markBillPaid(b700);
      expect((await repo.getCustomerById(target.id))?.dueAmount, -1300.0);

      // Case B: Advance -600 with bill 350 -> -950
      await repo.saveCustomer(target.copyWith(dueAmount: -600));
      final b350 = BillModel(
        id: 'e1a_b350',
        customerId: target.id,
        customerName: target.name,
        periodStart: '2026-12-11',
        periodEnd: '2026-12-15',
        totalAmount: 350,
        paidAmount: 0,
        status: BillStatus.unpaid,
        createdAt: 2000,
      );
      await repo.saveBill(b350);
      await repo.markBillPaid(b350);
      expect((await repo.getCustomerById(target.id))?.dueAmount, -950.0);

      // Case C: Due 100 (Anju: -600 advance + 700 deliveries) with bill 700 -> -600
      await repo.saveCustomer(target.copyWith(dueAmount: 100));
      final bAnju = BillModel(
        id: 'e1a_anju',
        customerId: target.id,
        customerName: target.name,
        periodStart: '2026-12-16',
        periodEnd: '2026-12-19',
        totalAmount: 700,
        paidAmount: 0,
        status: BillStatus.unpaid,
        createdAt: 3000,
      );
      await repo.saveBill(bAnju);
      await repo.markBillPaid(bAnju);
      expect((await repo.getCustomerById(target.id))?.dueAmount, -600.0);
    });
  });

  group('V9-E1a(4): AppRouterLogic.redirect for /app-blocked lifecycle', () {
    test('routes blocked non-admin users to /app-blocked, stays without looping, and redirects to /auth on sign-out', () {
      for (final role in [UserRole.vendor, UserRole.staff, UserRole.customer]) {
        expect(
          AppRouterLogic.redirect(
            location: '/dashboard',
            onboardingDone: true,
            authed: true,
            role: role,
            currentRefId: 'ref_1',
            subActive: true,
            blockReason: 'update',
          ),
          '/app-blocked?reason=update',
        );
        expect(
          AppRouterLogic.redirect(
            location: '/app-blocked',
            onboardingDone: true,
            authed: true,
            role: role,
            currentRefId: 'ref_1',
            subActive: true,
            blockReason: 'update',
          ),
          isNull,
        );
      }

      // Signing out while on /app-blocked redirects cleanly to /auth.
      expect(
        AppRouterLogic.redirect(
          location: '/app-blocked',
          onboardingDone: true,
          authed: false,
          role: UserRole.vendor,
          currentRefId: '',
          subActive: true,
          blockReason: 'maintenance',
        ),
        '/auth',
      );

      // Once unblocked, /app-blocked redirects back to /dashboard.
      expect(
        AppRouterLogic.redirect(
          location: '/app-blocked',
          onboardingDone: true,
          authed: true,
          role: UserRole.vendor,
          currentRefId: '',
          subActive: true,
          blockReason: null,
        ),
        '/dashboard',
      );
    });
  });
}
