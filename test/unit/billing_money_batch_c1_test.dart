import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/core/services/pdf_bill_service.dart';
import 'package:waterflow_business/core/utils/balance_calculator.dart';
import 'package:waterflow_business/data/models/bill_model.dart';
import 'package:waterflow_business/data/models/customer_model.dart';
import 'package:waterflow_business/data/models/delivery_model.dart';
import 'package:waterflow_business/data/models/enums.dart';
import 'package:waterflow_business/data/models/vendor_model.dart';
import 'package:waterflow_business/data/repositories/demo_water_repository.dart';
import 'package:waterflow_business/features/deliveries/quick_delivery_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BUG-06 markBillPaid reduces customer dueAmount atomically & idempotently', () {
    test('markBillPaid reduces dueAmount by unpaidDelta and does not double-deduct', () async {
      final repo = DemoWaterRepository();
      final customers = await repo.getCustomers();
      final target = customers.first;
      await repo.saveCustomer(target.copyWith(dueAmount: 500));

      const bill = BillModel(
        id: 'bill_bug06_1',
        customerId: 'cust_1',
        customerName: 'Test',
        periodStart: '2026-12-01',
        periodEnd: '2026-12-15',
        totalAmount: 300,
        paidAmount: 100,
        status: BillStatus.partial,
        createdAt: 1000,
      );
      final realBill = BillModel(
        id: bill.id,
        customerId: target.id,
        customerName: target.name,
        periodStart: bill.periodStart,
        periodEnd: bill.periodEnd,
        totalAmount: bill.totalAmount,
        paidAmount: bill.paidAmount,
        status: bill.status,
        createdAt: bill.createdAt,
      );
      await repo.saveBill(realBill);

      await repo.markBillPaid(realBill);
      final afterFirst = await repo.getCustomerById(target.id);
      final billsAfterFirst = await repo.getBills(customerId: target.id);
      final updatedBill = billsAfterFirst.firstWhere((b) => b.id == realBill.id);

      expect(updatedBill.status, BillStatus.paid);
      expect(updatedBill.paidAmount, 300);
      expect(afterFirst?.dueAmount, 300); // 500 - (300 - 100)

      // Calling markBillPaid a second time must be a no-op (idempotent).
      await repo.markBillPaid(realBill);
      final afterSecond = await repo.getCustomerById(target.id);
      expect(afterSecond?.dueAmount, 300);
    });

    test('markBillPaid preserves negative customer dueAmount as Advance Credit (V9-E1a)', () async {
      final repo = DemoWaterRepository();
      final customers = await repo.getCustomers();
      final target = customers.first;
      await repo.saveCustomer(target.copyWith(dueAmount: 80));

      final bill = BillModel(
        id: 'bill_bug06_2',
        customerId: target.id,
        customerName: target.name,
        periodStart: '2026-12-01',
        periodEnd: '2026-12-15',
        totalAmount: 250,
        paidAmount: 0,
        status: BillStatus.unpaid,
        createdAt: 2000,
      );
      await repo.saveBill(bill);
      await repo.markBillPaid(bill);

      final updated = await repo.getCustomerById(target.id);
      expect(updated?.dueAmount, -170);
    });
  });

  group('BUG-07 PDF period filter & no fake UPI fallback', () {
    const customer = CustomerModel(
      id: 'c1',
      name: 'Ramesh Traders',
      phone: '9876543210',
      address: 'Market Road',
      city: 'Amravati',
      qrCodeId: 'WF-c1',
    );
    const bill = BillModel(
      id: 'bill_dec',
      customerId: 'c1',
      customerName: 'Ramesh Traders',
      periodStart: '2026-12-01',
      periodEnd: '2026-12-15',
      totalAmount: 100,
      paidAmount: 0,
      status: BillStatus.unpaid,
      createdAt: 1000,
    );

    test('buildUpiQrData returns null when vendor.upiId is empty or whitespace', () {
      const noUpiVendor = VendorModel(
        id: 'v1',
        businessName: 'Aqua Plant',
        ownerName: 'Owner',
        phone: '9999999999',
        upiId: '   ',
        address: 'Road',
        state: 'Maharashtra',
        city: 'Amravati',
        createdAt: 1000,
      );
      expect(PdfBillService.buildUpiQrData(vendor: noUpiVendor, bill: bill), isNull);

      final withUpi = noUpiVendor.copyWith(upiId: 'realplant@okaxis');
      final uri = PdfBillService.buildUpiQrData(vendor: withUpi, bill: bill);
      expect(uri, isNotNull);
      expect(uri, contains('pa=realplant%40okaxis'));
      expect(uri, isNot(contains('waterflow@upi')));
      expect(uri, isNot(contains('aquapure@upi')));
    });

    test('buildBillBytes succeeds without UPI QR when upiId is empty and filters deliveries to period', () async {
      const noUpiVendor = VendorModel(
        id: 'v1',
        businessName: 'Aqua Plant',
        ownerName: 'Owner',
        phone: '9999999999',
        upiId: '',
        address: 'Road',
        state: 'Maharashtra',
        city: 'Amravati',
        createdAt: 1000,
      );
      const inPeriod = DeliveryModel(
        id: 'd1',
        customerId: 'c1',
        customerName: 'Ramesh Traders',
        staffId: 's1',
        dateKey: '2026-12-05',
        items: [DeliveryItem(productId: 'jar_20l', productName: 'IN_PERIOD_ITEM', delivered: 2, emptyReturned: 2, rate: 50)],
        amountPaid: 0,
        paymentMode: PaymentMode.credit,
        timestamp: 0,
      );
      const outPeriod = DeliveryModel(
        id: 'd2',
        customerId: 'c1',
        customerName: 'Ramesh Traders',
        staffId: 's1',
        dateKey: '2026-11-15',
        items: [DeliveryItem(productId: 'jar_20l', productName: 'OUT_OF_PERIOD_ITEM', delivered: 5, emptyReturned: 5, rate: 50)],
        amountPaid: 0,
        paymentMode: PaymentMode.credit,
        timestamp: 0,
      );

      final filtered = BalanceCalculator.deliveriesForBillPeriod(const [inPeriod, outPeriod], bill);
      expect(filtered.length, 1);
      expect(filtered.first.id, 'd1');

      final bytes = await PdfBillService().buildBillBytes(
        vendor: noUpiVendor,
        customer: customer,
        bill: bill,
        deliveries: const [inPeriod, outPeriod],
      );
      expect(bytes.length, greaterThan(100));
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    });
  });

  group('BUG-18 QuickDeliverySheet Save validation rules', () {
    test('rejects negative rate, negative paidAmount, and all-zero no-op entries', () {
      expect(
        QuickDeliverySheet.canSave(
          hasProduct: true,
          saving: false,
          delivered: 1,
          returned: 1,
          rate: -10,
          paidAmount: 0,
        ),
        isFalse,
      );
      expect(
        QuickDeliverySheet.canSave(
          hasProduct: true,
          saving: false,
          delivered: 1,
          returned: 1,
          rate: 30,
          paidAmount: -5,
        ),
        isFalse,
      );
      expect(
        QuickDeliverySheet.canSave(
          hasProduct: true,
          saving: false,
          delivered: 0,
          returned: 0,
          rate: 30,
          paidAmount: 0,
        ),
        isFalse,
      );
      expect(
        QuickDeliverySheet.canSave(
          hasProduct: true,
          saving: false,
          delivered: 1,
          returned: 0,
          rate: null,
          paidAmount: 0,
        ),
        isFalse,
      );
    });

    test('allows payment-only, return-only, and valid delivery entries', () {
      // Cash/UPI collection with 0 jars delivered/returned
      expect(
        QuickDeliverySheet.canSave(
          hasProduct: true,
          saving: false,
          delivered: 0,
          returned: 0,
          rate: 30,
          paidAmount: 100,
        ),
        isTrue,
      );
      // Empty jar return only
      expect(
        QuickDeliverySheet.canSave(
          hasProduct: true,
          saving: false,
          delivered: 0,
          returned: 2,
          rate: 30,
          paidAmount: 0,
        ),
        isTrue,
      );
      // Standard delivery on credit with 0 paid
      expect(
        QuickDeliverySheet.canSave(
          hasProduct: true,
          saving: false,
          delivered: 2,
          returned: 1,
          rate: 25,
          paidAmount: 0,
        ),
        isTrue,
      );
    });
  });
}
