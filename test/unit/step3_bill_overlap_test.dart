import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/core/utils/balance_calculator.dart';
import 'package:waterflow_business/data/models/bill_model.dart';
import 'package:waterflow_business/data/models/customer_model.dart';
import 'package:waterflow_business/data/models/delivery_model.dart';
import 'package:waterflow_business/data/models/enums.dart';

BillModel _bill(String id, String customer, String start, String end) => BillModel(
      id: id,
      customerId: customer,
      customerName: 'Cust $customer',
      periodStart: start,
      periodEnd: end,
      totalAmount: 100,
      paidAmount: 0,
      status: BillStatus.unpaid,
      createdAt: 1000,
    );

void main() {
  group('Step 3: findOverlappingBill', () {
    final bills = [_bill('b1', 'c1', '2026-12-01', '2026-12-10')];

    test('same period overlaps', () {
      expect(
        BalanceCalculator.findOverlappingBill(bills,
            customerId: 'c1', periodStart: '2026-12-01', periodEnd: '2026-12-10')?.id,
        'b1',
      );
    });

    test('a bigger period containing the old one overlaps', () {
      expect(
        BalanceCalculator.findOverlappingBill(bills,
            customerId: 'c1', periodStart: '2026-12-01', periodEnd: '2026-12-20')?.id,
        'b1',
      );
    });

    test('touching on the last day overlaps', () {
      expect(
        BalanceCalculator.findOverlappingBill(bills,
            customerId: 'c1', periodStart: '2026-12-10', periodEnd: '2026-12-20')?.id,
        'b1',
      );
    });

    test('the next day does not overlap', () {
      expect(
        BalanceCalculator.findOverlappingBill(bills,
            customerId: 'c1', periodStart: '2026-12-11', periodEnd: '2026-12-20'),
        isNull,
      );
    });

    test('another customer never overlaps', () {
      expect(
        BalanceCalculator.findOverlappingBill(bills,
            customerId: 'c2', periodStart: '2026-12-01', periodEnd: '2026-12-10'),
        isNull,
      );
    });
  });

  group('Step 3: nextBillStart', () {
    test('no bills -> first day of the month', () {
      expect(
        BalanceCalculator.nextBillStart(
            bills: const [], customerId: 'c1', monthStart: '2026-12-01'),
        '2026-12-01',
      );
    });

    test('continues the day after the latest bill of this month', () {
      final bills = [
        _bill('b1', 'c1', '2026-12-01', '2026-12-10'),
        _bill('b2', 'c1', '2026-12-11', '2026-12-15'),
      ];
      expect(
        BalanceCalculator.nextBillStart(
            bills: bills, customerId: 'c1', monthStart: '2026-12-01'),
        '2026-12-16',
      );
    });

    test('ignores older months and other customers', () {
      final bills = [
        _bill('old', 'c1', '2026-11-01', '2026-11-30'),
        _bill('other', 'c2', '2026-12-01', '2026-12-18'),
      ];
      expect(
        BalanceCalculator.nextBillStart(
            bills: bills, customerId: 'c1', monthStart: '2026-12-01'),
        '2026-12-01',
      );
    });

    test('rolls over the month end correctly', () {
      final bills = [_bill('b1', 'c1', '2026-12-01', '2026-12-31')];
      expect(
        BalanceCalculator.nextBillStart(
            bills: bills, customerId: 'c1', monthStart: '2026-12-01'),
        '2027-01-01',
      );
    });
  });

  test('two bills in one month bill each delivery exactly once', () {
    const customer = CustomerModel(
      id: 'c1',
      name: 'Anju',
      phone: '9876543210',
      address: 'Main Road',
      qrCodeId: 'QR1',
    );
    DeliveryModel delivery(String id, String dateKey, double amountPaid) => DeliveryModel(
          id: id,
          customerId: 'c1',
          customerName: 'Anju',
          staffId: 's1',
          dateKey: dateKey,
          items: const [
            DeliveryItem(
              productId: 'jar_20l',
              productName: '20L Jar',
              delivered: 2,
              emptyReturned: 0,
              rate: 30,
            ),
          ],
          amountPaid: amountPaid,
          paymentMode: PaymentMode.credit,
          timestamp: 1000,
        );

    final deliveries = [
      delivery('d1', '2026-12-05', 0),
      delivery('d2', '2026-12-12', 0),
    ];

    final bill1 = BalanceCalculator.computeBill(
      id: 'b1',
      customer: customer,
      deliveries: deliveries,
      periodStart: '2026-12-01',
      periodEnd: '2026-12-10',
      createdAt: 1,
    );
    expect(bill1.totalAmount, 60);

    final nextStart = BalanceCalculator.nextBillStart(
      bills: [bill1],
      customerId: 'c1',
      monthStart: '2026-12-01',
    );
    expect(nextStart, '2026-12-11');

    final bill2 = BalanceCalculator.computeBill(
      id: 'b2',
      customer: customer,
      deliveries: deliveries,
      periodStart: nextStart,
      periodEnd: '2026-12-20',
      createdAt: 2,
    );
    expect(bill2.totalAmount, 60);
    expect(bill1.totalAmount + bill2.totalAmount, 120);
    expect(
      BalanceCalculator.findOverlappingBill([bill1],
          customerId: 'c1', periodStart: bill2.periodStart, periodEnd: bill2.periodEnd),
      isNull,
    );
  });
}
