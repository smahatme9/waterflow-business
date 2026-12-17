import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/core/utils/balance_calculator.dart';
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
  });
}
