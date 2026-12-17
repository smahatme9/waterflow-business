import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/data/models/delivery_model.dart';
import 'package:waterflow_business/data/models/enums.dart';
import 'package:waterflow_business/data/repositories/demo_water_repository.dart';

void main() {
  test('DemoWaterRepository seeds 6 SKUs and updates balances on delivery/delete', () async {
    final repo = DemoWaterRepository();
    final products = await repo.getProducts();
    expect(products.length, 6);

    final customersBefore = await repo.getCustomers();
    final target = customersBefore.first;
    final initialDue = target.dueAmount;
    final initialJars = target.jarBalances['jar_20l'] ?? 0;

    const del = DeliveryModel(
      id: 'test_del_1',
      customerId: 'cust_1',
      customerName: 'Suresh Kulkarni',
      staffId: 'staff_1',
      dateKey: '2026-12-17',
      items: [DeliveryItem(productId: 'jar_20l', productName: '20L Normal Jar', delivered: 2, emptyReturned: 1, rate: 30)],
      amountPaid: 0,
      paymentMode: PaymentMode.credit,
      timestamp: 99999,
    );

    await repo.recordDelivery(del);
    final afterRecord = (await repo.getCustomers()).firstWhere((c) => c.id == target.id);
    expect(afterRecord.dueAmount, initialDue + 60);
    expect(afterRecord.jarBalances['jar_20l'], initialJars + 1);

    await repo.deleteDelivery(del);
    final afterDelete = (await repo.getCustomers()).firstWhere((c) => c.id == target.id);
    expect(afterDelete.dueAmount, initialDue);
    expect(afterDelete.jarBalances['jar_20l'], initialJars);
  });
}
