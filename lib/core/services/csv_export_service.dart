import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/delivery_model.dart';

class CsvExportService {
  /// Excel needs a UTF-8 BOM to show Hindi/Marathi text correctly.
  static const String utf8Bom = '\uFEFF';

  String _escape(Object? v) {
    final s = (v ?? '').toString().replaceAll('"', '""');
    return '"$s"';
  }

  String customersCsv(List<CustomerModel> customers) {
    final buffer = StringBuffer();
    buffer.writeln('ID,Name,Phone,Address,City,State,DueAmount,JarsInUse,Active');
    for (final c in customers) {
      buffer.writeln([
        _escape(c.id),
        _escape(c.name),
        _escape(c.phone),
        _escape(c.address),
        _escape(c.city),
        _escape(c.state),
        _escape(c.dueAmount.toStringAsFixed(2)),
        _escape(c.totalJarsInUse),
        _escape(c.isActive),
      ].join(','));
    }
    return buffer.toString();
  }

  Future<File> exportCustomers(List<CustomerModel> customers) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/waterflow_customers.csv');
    return file.writeAsString('$utf8Bom${customersCsv(customers)}', flush: true);
  }

  String deliveriesCsv(List<DeliveryModel> deliveries) {
    final buffer = StringBuffer();
    buffer.writeln('Date,ID,Customer,StaffID,Delivered,Returned,BillTotal,AmountPaid,PaymentMode');
    for (final d in deliveries) {
      buffer.writeln([
        _escape(d.dateKey),
        _escape(d.id),
        _escape(d.customerName),
        _escape(d.staffId),
        _escape(d.totalDelivered),
        _escape(d.totalReturned),
        _escape(d.billTotal.toStringAsFixed(2)),
        _escape(d.amountPaid.toStringAsFixed(2)),
        _escape(d.paymentMode.label),
      ].join(','));
    }
    return buffer.toString();
  }

  Future<File> exportDeliveries(List<DeliveryModel> deliveries) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/waterflow_deliveries.csv');
    return file.writeAsString('$utf8Bom${deliveriesCsv(deliveries)}', flush: true);
  }
}
