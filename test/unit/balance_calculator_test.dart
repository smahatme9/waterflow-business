import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/core/utils/balance_calculator.dart';
import 'package:waterflow_business/data/models/bill_model.dart';
import 'package:waterflow_business/data/models/customer_model.dart';
import 'package:waterflow_business/data/models/delivery_model.dart';
import 'package:waterflow_business/data/models/enums.dart';
import 'package:waterflow_business/data/models/product_model.dart';

void main() {
  const jarProduct = ProductModel(
    id: 'jar_20l',
    name: '20L Normal Jar',
    sku: ProductSku.jar20l,
    unitPrice: 30,
    depositAmount: 200,
    stockTotal: 100,
    stockInUse: 20,
  );

  const baseCustomer = CustomerModel(
    id: 'c1',
    name: 'Test Customer',
    phone: '9999999999',
    address: 'Main Road',
    qrCodeId: 'WF-c1',
    dueAmount: 100,
    jarBalances: {'jar_20l': 3},
    customRates: {'jar_20l': 25},
  );

  test('effectiveRate prefers customer custom rate override', () {
    expect(BalanceCalculator.effectiveRate(customer: baseCustomer, product: jarProduct), 25);
    final standardCustomer = baseCustomer.copyWith(customRates: {});
    expect(BalanceCalculator.effectiveRate(customer: standardCustomer, product: jarProduct), 30);
  });

  test('applyDelivery and revertDelivery update jar balance and due atomically', () {
    const delivery = DeliveryModel(
      id: 'd1',
      customerId: 'c1',
      customerName: 'Test Customer',
      staffId: 's1',
      dateKey: '2026-12-17',
      items: [DeliveryItem(productId: 'jar_20l', productName: '20L Normal Jar', delivered: 4, emptyReturned: 2, rate: 25)],
      amountPaid: 60,
      paymentMode: PaymentMode.cash,
      timestamp: 1000,
    );

    final updated = BalanceCalculator.applyDelivery(baseCustomer, delivery);
    expect(updated.jarBalances['jar_20l'], 5);
    expect(updated.dueAmount, 140);

    final reverted = BalanceCalculator.revertDelivery(updated, delivery);
    expect(reverted.jarBalances['jar_20l'], 3);
    expect(reverted.dueAmount, 100);
  });

  test('applyDelivery supports negative dueAmount (Advance Credit) and is exactly invertible (BUG-16)', () {
    const overpayment = DeliveryModel(
      id: 'd_adv',
      customerId: 'c1',
      customerName: 'Test Customer',
      staffId: 's1',
      dateKey: '2026-12-17',
      items: [DeliveryItem(productId: 'jar_20l', productName: '20L Normal Jar', delivered: 1, emptyReturned: 5, rate: 25)],
      amountPaid: 200,
      paymentMode: PaymentMode.upi,
      timestamp: 1500,
    );

    // Base due is 100, total is 25, paid is 200 -> delta = -175 -> newDue = -75 (Advance Credit)
    // Base jars is 3, delivered 1, returned 5 -> new jars = -1
    final after = BalanceCalculator.applyDelivery(baseCustomer, overpayment);
    expect(after.dueAmount, -75);
    expect(after.jarBalances['jar_20l'], -1);

    // Reverting restores the exact starting state without clamp drift.
    final reverted = BalanceCalculator.revertDelivery(after, overpayment);
    expect(reverted.dueAmount, 100);
    expect(reverted.jarBalances['jar_20l'], 3);
  });

  test('inventory stockInUse updates and reverts accurately', () {
    const item = DeliveryItem(productId: 'jar_20l', productName: '20L Normal Jar', delivered: 5, emptyReturned: 2, rate: 30);
    final after = BalanceCalculator.applyDeliveryToInventory(jarProduct, item);
    expect(after.stockInUse, 23);
    expect(after.stockAvailable, 77);

    final reverted = BalanceCalculator.revertDeliveryFromInventory(after, item);
    expect(reverted.stockInUse, 20);
  });

  test('computeBill totals matching period deliveries and sets BillStatus', () {
    const d1 = DeliveryModel(
      id: 'd1',
      customerId: 'c1',
      customerName: 'Test Customer',
      staffId: 's1',
      dateKey: '2026-12-05',
      items: [DeliveryItem(productId: 'jar_20l', productName: '20L Jar', delivered: 4, emptyReturned: 4, rate: 25)],
      amountPaid: 50,
      paymentMode: PaymentMode.cash,
      timestamp: 1000,
    );
    const dOutside = DeliveryModel(
      id: 'd2',
      customerId: 'c1',
      customerName: 'Test Customer',
      staffId: 's1',
      dateKey: '2026-11-28',
      items: [DeliveryItem(productId: 'jar_20l', productName: '20L Jar', delivered: 10, emptyReturned: 10, rate: 25)],
      amountPaid: 0,
      paymentMode: PaymentMode.credit,
      timestamp: 900,
    );

    final bill = BalanceCalculator.computeBill(
      id: 'b1',
      customer: baseCustomer,
      deliveries: [d1, dOutside],
      periodStart: '2026-12-01',
      periodEnd: '2026-12-31',
      createdAt: 2000,
    );
    expect(bill.totalAmount, 100);
    expect(bill.paidAmount, 50);
    expect(bill.balanceDue, 50);
    expect(bill.status, BillStatus.partial);
    expect(BalanceCalculator.billUnpaidDelta(bill), 50);
  });

  test('deliveriesForBillPeriod and findDuplicateBill filter accurately (BUG-07, BUG-16)', () {
    const bill = BillModel(
      id: 'b1',
      customerId: 'c1',
      customerName: 'Test Customer',
      periodStart: '2026-12-01',
      periodEnd: '2026-12-15',
      totalAmount: 100,
      paidAmount: 0,
      status: BillStatus.unpaid,
      createdAt: 1000,
    );
    const inRange = DeliveryModel(
      id: 'd_in',
      customerId: 'c1',
      customerName: 'Test Customer',
      staffId: 's1',
      dateKey: '2026-12-10',
      items: [],
      amountPaid: 0,
      paymentMode: PaymentMode.credit,
      timestamp: 1000,
    );
    const afterRange = DeliveryModel(
      id: 'd_out',
      customerId: 'c1',
      customerName: 'Test Customer',
      staffId: 's1',
      dateKey: '2026-12-20',
      items: [],
      amountPaid: 0,
      paymentMode: PaymentMode.credit,
      timestamp: 2000,
    );
    const otherCustomer = DeliveryModel(
      id: 'd_other',
      customerId: 'c2',
      customerName: 'Other',
      staffId: 's1',
      dateKey: '2026-12-10',
      items: [],
      amountPaid: 0,
      paymentMode: PaymentMode.credit,
      timestamp: 1500,
    );

    final filtered = BalanceCalculator.deliveriesForBillPeriod(
      const [inRange, afterRange, otherCustomer],
      bill,
    );
    expect(filtered.map((d) => d.id).toList(), ['d_in']);

    final dup = BalanceCalculator.findDuplicateBill(
      const [bill],
      customerId: 'c1',
      periodStart: '2026-12-01',
      periodEnd: '2026-12-15',
    );
    expect(dup?.id, 'b1');

    final noDup = BalanceCalculator.findDuplicateBill(
      const [bill],
      customerId: 'c1',
      periodStart: '2026-12-01',
      periodEnd: '2026-12-31',
    );
    expect(noDup, isNull);
  });
}
