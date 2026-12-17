import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../data/models/bill_model.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/delivery_model.dart';
import '../../data/models/vendor_model.dart';
import '../utils/formatters.dart';

class PdfBillService {
  /// Formats a delivery row's date and time cleanly (e.g. "17 Dec, 04:10 PM").
  static String formatDeliveryDateTime(DeliveryModel delivery) {
    if (delivery.timestamp > 0) {
      return AppFormatters.displayDateTime(
        DateTime.fromMillisecondsSinceEpoch(delivery.timestamp),
      );
    }
    return delivery.dateKey;
  }

  /// Formats the invoice generated timestamp (e.g. "17 Dec, 04:10 PM").
  static String formatInvoiceGeneratedAt(int createdAtMs) {
    final dt = createdAtMs > 0
        ? DateTime.fromMillisecondsSinceEpoch(createdAtMs)
        : DateTime.now();
    return AppFormatters.displayDateTime(dt);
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

    final upiData = AppFormatters.buildUpiUri(
      upiId: vendor.upiId.isEmpty ? 'waterflow@upi' : vendor.upiId,
      payeeName: vendor.businessName,
      amount: bill.balanceDue > 0 ? bill.balanceDue : bill.totalAmount,
      note: 'Bill ${bill.id}',
    );

    final locationLine = [
      if (vendor.city.isNotEmpty) vendor.city,
      if (vendor.state.isNotEmpty) vendor.state,
    ].join(', ');
    final phoneText = vendor.phone.trim().isNotEmpty ? 'Ph: ${vendor.phone.trim()}' : 'Ph: Not set';
    final generatedText = formatInvoiceGeneratedAt(bill.createdAt);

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
                  if (vendor.address.trim().isNotEmpty) pw.Text(vendor.address.trim()),
                  pw.Text('${locationLine.isNotEmpty ? '$locationLine | ' : ''}$phoneText'),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('INVOICE', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
                  pw.Text('ID: ${bill.id}'),
                  pw.Text('${bill.periodStart} to ${bill.periodEnd}'),
                  pw.Text('Generated: $generatedText', style: const pw.TextStyle(fontSize: 9)),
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
              for (final d in deliveries)
                for (final i in d.items)
                  [
                    formatDeliveryDateTime(d),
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
                  if (vendor.upiId.trim().isNotEmpty)
                    pw.Text(vendor.upiId.trim(), style: const pw.TextStyle(fontSize: 9)),
                ],
              ),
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
