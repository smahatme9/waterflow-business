import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/data/models/bill_model.dart';
import 'package:waterflow_business/data/models/customer_model.dart';
import 'package:waterflow_business/data/models/delivery_model.dart';
import 'package:waterflow_business/data/models/enums.dart';
import 'package:waterflow_business/data/models/expense_model.dart';
import 'package:waterflow_business/data/models/group_model.dart';
import 'package:waterflow_business/data/models/maintenance_model.dart';
import 'package:waterflow_business/data/models/order_model.dart';
import 'package:waterflow_business/data/models/product_model.dart';
import 'package:waterflow_business/data/models/staff_model.dart';
import 'package:waterflow_business/data/models/vendor_model.dart';

void main() {
  test('All core models round-trip cleanly through toJson / fromJson', () {
    const v = VendorModel(id: 'v1', businessName: 'Aqua', ownerName: 'Raj', phone: '9999', upiId: 'a@upi', address: 'Road', state: 'Maharashtra', city: 'Amravati', createdAt: 1);
    expect(VendorModel.fromJson('v1', v.toJson()).businessName, 'Aqua');

    const s = StaffModel(id: 's1', name: 'Vikram', phone: '8888', assignedVehicle: 'MH-27-1');
    expect(StaffModel.fromJson('s1', s.toJson()).assignedVehicle, 'MH-27-1');

    const g = GroupModel(id: 'g1', name: 'Morning', area: 'Civil Lines', defaultRate: 30);
    expect(GroupModel.fromJson('g1', g.toJson()).area, 'Civil Lines');

    const p = ProductModel(id: 'jar_20l', name: '20L Jar', sku: ProductSku.jar20l, unitPrice: 30, stockTotal: 100);
    expect(ProductModel.fromJson('jar_20l', p.toJson()).sku, ProductSku.jar20l);

    const c = CustomerModel(id: 'c1', name: 'Suresh', phone: '7777', address: 'Lane 1', qrCodeId: 'WF-c1', jarBalances: {'jar_20l': 2});
    expect(CustomerModel.fromJson('c1', c.toJson()).jarBalances['jar_20l'], 2);

    const d = DeliveryModel(
      id: 'd1',
      customerId: 'c1',
      customerName: 'Suresh',
      staffId: 's1',
      dateKey: '2026-12-17',
      items: [DeliveryItem(productId: 'jar_20l', productName: '20L Jar', delivered: 2, emptyReturned: 1, rate: 30)],
      amountPaid: 60,
      paymentMode: PaymentMode.upi,
      timestamp: 123,
    );
    expect(DeliveryModel.fromJson('d1', d.toJson()).paymentMode, PaymentMode.upi);

    const o = OrderModel(id: 'o1', customerId: 'c1', customerName: 'Suresh', customerPhone: '7777', productId: 'jar_20l', productName: '20L Jar', quantity: 2, scheduledAt: 1, createdAt: 1);
    expect(OrderModel.fromJson('o1', o.toJson()).status, OrderStatus.pending);

    const b = BillModel(id: 'b1', customerId: 'c1', customerName: 'Suresh', periodStart: '2026-12-01', periodEnd: '2026-12-31', totalAmount: 300, paidAmount: 300, status: BillStatus.paid, createdAt: 1);
    expect(BillModel.fromJson('b1', b.toJson()).status, BillStatus.paid);

    const e = ExpenseModel(id: 'e1', title: 'Diesel', category: 'Fuel', amount: 500, dateMs: 1);
    expect(ExpenseModel.fromJson('e1', e.toJson()).amount, 500);

    const m = MaintenanceModel(id: 'm1', category: MaintenanceCategory.plant, description: 'Filter', cost: 1200, dateMs: 1);
    expect(MaintenanceModel.fromJson('m1', m.toJson()).category, MaintenanceCategory.plant);
  });
}
