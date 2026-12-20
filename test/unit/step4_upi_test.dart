import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/core/services/pdf_bill_service.dart';
import 'package:waterflow_business/core/utils/formatters.dart';
import 'package:waterflow_business/data/models/bill_model.dart';
import 'package:waterflow_business/data/models/enums.dart';
import 'package:waterflow_business/data/models/vendor_model.dart';

const _vendor = VendorModel(
  id: 'v1',
  businessName: 'Aqua Plant',
  ownerName: 'Owner',
  phone: '9999999999',
  upiId: 'plant@okaxis',
  address: 'Road',
  state: 'Maharashtra',
  city: 'Amravati',
  createdAt: 1000,
);

BillModel _bill({
  required double total,
  required double paid,
  required BillStatus status,
}) =>
    BillModel(
      id: 'b1',
      customerId: 'c1',
      customerName: 'Cust',
      periodStart: '2026-12-01',
      periodEnd: '2026-12-15',
      totalAmount: total,
      paidAmount: paid,
      status: status,
      createdAt: 1000,
    );

void main() {
  group('Step 4: AppFormatters.buildUpiUri', () {
    test('amount 0 omits the am parameter (static QR)', () {
      final uri = AppFormatters.buildUpiUri(
        upiId: 'plant@okaxis',
        payeeName: 'Aqua Plant',
        amount: 0,
      );
      expect(uri, isNot(contains('am=')));
      expect(uri, contains('pa=plant%40okaxis'));
      expect(uri, contains('cu=INR'));
    });

    test('positive amount is sent with two decimals', () {
      final uri = AppFormatters.buildUpiUri(
        upiId: 'plant@okaxis',
        payeeName: 'Aqua Plant',
        amount: 200,
      );
      expect(uri, contains('am=200.00'));
    });

    test('spaces are encoded as %20, never +', () {
      final uri = AppFormatters.buildUpiUri(
        upiId: 'plant@okaxis',
        payeeName: 'Aqua Plant Nagpur',
        amount: 10,
        note: 'Water Bill Payment',
      );
      expect(uri, isNot(contains('+')));
      expect(uri, contains('pn=Aqua%20Plant%20Nagpur'));
      expect(uri, contains('tn=Water%20Bill%20Payment'));
    });

    test('ampersand in a name is escaped so it cannot add a parameter', () {
      final uri = AppFormatters.buildUpiUri(
        upiId: 'plant@okaxis',
        payeeName: 'A & B Water',
        amount: 10,
      );
      expect(uri, contains('pn=A%20%26%20B%20Water'));
    });

    test('upi id and name are trimmed; empty note is omitted', () {
      final uri = AppFormatters.buildUpiUri(
        upiId: '  plant@okaxis ',
        payeeName: ' Aqua ',
        amount: 5,
        note: '  ',
      );
      expect(uri, contains('pa=plant%40okaxis'));
      expect(uri, contains('pn=Aqua&'));
      expect(uri, isNot(contains('tn=')));
    });
  });

  group('Step 4: PdfBillService.buildUpiQrData', () {
    test('unpaid bill asks for the full balance', () {
      final uri = PdfBillService.buildUpiQrData(
        vendor: _vendor,
        bill: _bill(total: 300, paid: 0, status: BillStatus.unpaid),
      );
      expect(uri, isNotNull);
      expect(uri, contains('am=300.00'));
    });

    test('partial bill asks only for the remaining balance', () {
      final uri = PdfBillService.buildUpiQrData(
        vendor: _vendor,
        bill: _bill(total: 100, paid: 30, status: BillStatus.partial),
      );
      expect(uri, contains('am=70.00'));
    });

    test('fully paid bill has no payment QR', () {
      expect(
        PdfBillService.buildUpiQrData(
          vendor: _vendor,
          bill: _bill(total: 300, paid: 300, status: BillStatus.paid),
        ),
        isNull,
      );
    });

    test('overpaid bill has no payment QR', () {
      expect(
        PdfBillService.buildUpiQrData(
          vendor: _vendor,
          bill: _bill(total: 200, paid: 250, status: BillStatus.paid),
        ),
        isNull,
      );
    });
  });
}
