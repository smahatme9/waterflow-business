import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../data/models/bill_model.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/delivery_model.dart';
import '../../data/models/vendor_model.dart';
import '../utils/balance_calculator.dart';
import '../utils/formatters.dart';

class PdfBillService {
  /// Builds the UPI QR payload when vendor has configured a non-empty UPI ID
  /// AND the bill still has an unpaid balance. Returns `null` otherwise, so no
  /// fake fallback QR (BUG-07) and no payment QR on an already-paid bill.
  static String? buildUpiQrData({
    required VendorModel vendor,
    required BillModel bill,
  }) {
    final cleanUpiId = vendor.upiId.trim();
    if (cleanUpiId.isEmpty || bill.balanceDue <= 0) return null;
    return AppFormatters.buildUpiUri(
      upiId: cleanUpiId,
      payeeName: vendor.businessName,
      amount: bill.balanceDue,
      note: 'Bill ${bill.id}',
    );
  }

  Future<pw.Font?> _tryLoadDevanagariFont() async {
    try {
      final data = await rootBundle.load('assets/fonts/NotoSansDevanagari-Regular.ttf');
      return pw.Font.ttf(data);
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List> buildBillBytes({
    required VendorModel vendor,
    required CustomerModel customer,
    required BillModel bill,
    required List<DeliveryModel> deliveries,
  }) async {
    final font = await _tryLoadDevanagariFont();
    final theme = font != null
        ? pw.ThemeData.withFont(base: font, bold: font)
        : pw.ThemeData.base();
    final doc = pw.Document(theme: theme);
    final generatedAt = AppFormatters.displayDateTime(DateTime.now());

    final periodDeliveries = BalanceCalculator.deliveriesForBillPeriod(deliveries, bill);
    final cleanUpiId = vendor.upiId.trim();
    final upiData = buildUpiQrData(vendor: vendor, bill: bill);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    vendor.businessName.isNotEmpty ? vendor.businessName : 'WaterFlow Business',
                    style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
                  ),
                  if (vendor.address.isNotEmpty) pw.Text(vendor.address),
                  pw.Text(
                    '${vendor.city}, ${vendor.state}${vendor.phone.isNotEmpty ? ' | Ph: ${vendor.phone}' : ''}',
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('INVOICE', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
                  pw.Text('ID: ${bill.id}', style: const pw.TextStyle(fontSize: 10)),
                  pw.Text('${bill.periodStart} to ${bill.periodEnd}', style: const pw.TextStyle(fontSize: 10)),
                  pw.Text('Generated: $generatedAt', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                ],
              ),
            ],
          ),
          pw.Divider(height: 24),
          pw.Text('Bill To:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.Text(customer.name),
          pw.Text('${customer.address}, ${customer.city}'),
          pw.Text('Phone: ${customer.phone}'),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headers: const ['Date & Time', 'Item', 'Delivered', 'Returned', 'Rate', 'Amount'],
            data: [
              for (final d in periodDeliveries)
                for (final i in d.items)
                  [
                    d.timestamp > 0
                        ? AppFormatters.displayDateTime(DateTime.fromMillisecondsSinceEpoch(d.timestamp))
                        : d.dateKey,
                    i.productName,
                    '${i.delivered}',
                    '${i.emptyReturned}',
                    'Rs. ${i.rate.toStringAsFixed(0)}',
                    'Rs. ${i.lineTotal.toStringAsFixed(0)}',
                  ],
            ],
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            cellPadding: const pw.EdgeInsets.all(6),
          ),
          pw.SizedBox(height: 16),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (upiData != null)
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('Scan to Pay via UPI:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 6),
                    pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(),
                      data: upiData,
                      width: 90,
                      height: 90,
                    ),
                    pw.Text(cleanUpiId, style: const pw.TextStyle(fontSize: 9)),
                  ],
                )
              else
                pw.SizedBox(width: 1),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('Total Amount: Rs. ${bill.totalAmount.toStringAsFixed(0)}'),
                  pw.Text('Paid: Rs. ${bill.paidAmount.toStringAsFixed(0)}'),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Balance Due: Rs. ${bill.balanceDue.toStringAsFixed(0)}',
                    style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
                  ),
                  pw.Text('Status: ${bill.status.label}'),
                ],
              ),
            ],
          ),
        ],
      ),
    );
    return doc.save();
  }

  Future<File> saveTempPdf({
    required VendorModel vendor,
    required CustomerModel customer,
    required BillModel bill,
    required List<DeliveryModel> deliveries,
  }) async {
    final bytes = await buildBillBytes(
      vendor: vendor,
      customer: customer,
      bill: bill,
      deliveries: deliveries,
    );
    final dir = await getTemporaryDirectory();
    final safeName = customer.name.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
    final file = File('${dir.path}/bill_${safeName}_${bill.id}.pdf');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }
}
