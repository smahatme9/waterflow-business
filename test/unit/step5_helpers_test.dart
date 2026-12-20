import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/core/services/csv_export_service.dart';
import 'package:waterflow_business/core/utils/amount_validator.dart';
import 'package:waterflow_business/data/models/customer_model.dart';
import 'package:waterflow_business/data/models/delivery_model.dart';
import 'package:waterflow_business/data/models/enums.dart';

void main() {
  group('Step 5: AmountValidator', () {
    test('entry amount must be finite and greater than 0', () {
      expect(AmountValidator.isValidEntryAmount(0.01), isTrue);
      expect(AmountValidator.isValidEntryAmount(500), isTrue);
      expect(AmountValidator.isValidEntryAmount(0), isFalse);
      expect(AmountValidator.isValidEntryAmount(-5), isFalse);
      expect(AmountValidator.isValidEntryAmount(double.nan), isFalse);
      expect(AmountValidator.isValidEntryAmount(double.infinity), isFalse);
    });

    test('cost may be 0 but not negative or non-finite', () {
      expect(AmountValidator.isValidCost(0), isTrue);
      expect(AmountValidator.isValidCost(1200.5), isTrue);
      expect(AmountValidator.isValidCost(-1), isFalse);
      expect(AmountValidator.isValidCost(double.nan), isFalse);
      expect(AmountValidator.isValidCost(double.infinity), isFalse);
    });

    test('text that Dart parses as NaN or Infinity is rejected', () {
      expect(AmountValidator.isValidEntryAmount(double.tryParse('NaN') ?? 0), isFalse);
      expect(AmountValidator.isValidEntryAmount(double.tryParse('Infinity') ?? 0), isFalse);
      expect(AmountValidator.isValidEntryAmount(double.tryParse('abc') ?? 0), isFalse);
    });
  });

  group('Step 5: CsvExportService', () {
    final service = CsvExportService();

    test('BOM constant is the Unicode byte order mark', () {
      expect(CsvExportService.utf8Bom.codeUnitAt(0), 0xFEFF);
      expect(CsvExportService.utf8Bom.length, 1);
    });

    test('customers CSV escapes quotes and keeps commas and Hindi text', () {
      const c = CustomerModel(
        id: 'c1',
        name: 'Ravi "Raja" Kumar',
        phone: '9876543210',
        address: 'Plot 4, Main Road',
        city: 'नागपूर',
        qrCodeId: 'QR1',
        dueAmount: 125.5,
      );
      final csv = service.customersCsv([c]);
      final lines = csv.trim().split('\n');
      expect(lines.first, 'ID,Name,Phone,Address,City,State,DueAmount,JarsInUse,Active');
      expect(lines[1], contains('"Ravi ""Raja"" Kumar"'));
      expect(lines[1], contains('"Plot 4, Main Road"'));
      expect(lines[1], contains('"नागपूर"'));
      expect(lines[1], contains('"125.50"'));
    });

    test('deliveries CSV has one row per delivery with totals', () {
      const d = DeliveryModel(
        id: 'd1',
        customerId: 'c1',
        customerName: 'Anju',
        staffId: 's1',
        dateKey: '2026-12-05',
        items: [
          DeliveryItem(
            productId: 'jar_20l',
            productName: '20L Jar',
            delivered: 2,
            emptyReturned: 1,
            rate: 30,
          ),
        ],
        amountPaid: 40,
        paymentMode: PaymentMode.cash,
        timestamp: 1000,
      );
      final csv = service.deliveriesCsv([d]);
      final lines = csv.trim().split('\n');
      expect(lines.length, 2);
      expect(lines.first,
          'Date,ID,Customer,StaffID,Delivered,Returned,BillTotal,AmountPaid,PaymentMode');
      expect(lines[1], contains('"2026-12-05"'));
      expect(lines[1], contains('"Anju"'));
      expect(lines[1], contains('"60.00"'));
      expect(lines[1], contains('"40.00"'));
    });
  });
}
