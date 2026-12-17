import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/delivery_model.dart';

class CsvExportService {
  String _escape(Object? v) {
    final s = (v ?? '').toString().replaceAll('"', '""');
    return '"$s"';
  }

  Future<File> exportCustomers(List<CustomerModel> customers) async {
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
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/waterflow_customers.csv');
    return file.writeAsString(buffer.toString(), flush: true);
  }

  Future<File> exportDeliveries(List<DeliveryModel> deliveries) async {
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
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/waterflow_deliveries.csv');
    return file.writeAsString(buffer.toString(), flush: true);
  }
}
