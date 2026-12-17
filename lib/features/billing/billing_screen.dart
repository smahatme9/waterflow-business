import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/balance_calculator.dart';
import '../../core/utils/formatters.dart';
import '../../data/repositories/providers.dart';

class BillingScreen extends ConsumerWidget {
  const BillingScreen({super.key});

  Future<void> _generateBill(BuildContext context, WidgetRef ref) async {
    final customers = ref.read(customersProvider).valueOrNull ?? [];
    final allDeliveries = ref.read(deliveriesProvider).valueOrNull ?? [];
    if (customers.isEmpty) return;

    var selected = customers.first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Generate Monthly PDF Bill'),
          content: DropdownButtonFormField(
            value: selected,
            decoration: const InputDecoration(labelText: 'Customer'),
            items: customers.map((c) => DropdownMenuItem(value: c, child: Text(c.name))).toList(),
            onChanged: (v) {
              if (v != null) setState(() => selected = v);
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Generate')),
          ],
        ),
      ),
    );

    if (ok != true) return;
    final now = DateTime.now();
    final start = AppFormatters.dateKey(DateTime(now.year, now.month, 1));
    final end = AppFormatters.dateKey(now);
    final bill = BalanceCalculator.computeBill(
      id: 'bill_${now.millisecondsSinceEpoch}',
      customer: selected,
      deliveries: allDeliveries,
      periodStart: start,
      periodEnd: end,
      createdAt: now.millisecondsSinceEpoch,
    );
    await ref.read(waterRepositoryProvider).saveBill(bill);
    triggerRefresh(ref);
  }

  Future<void> _shareOnWhatsApp(BuildContext context, WidgetRef ref, String billId) async {
    final vendor = await ref.read(waterRepositoryProvider).getVendor();
    final bills = await ref.read(waterRepositoryProvider).getBills();
    final bill = bills.where((b) => b.id == billId).firstOrNull;
    if (bill == null) return;
    final customers = await ref.read(waterRepositoryProvider).getCustomers();
    final customer = customers.where((c) => c.id == bill.customerId).firstOrNull;
    if (customer == null) return;
    final deliveries = await ref.read(waterRepositoryProvider).getDeliveries(customerId: customer.id);

    final file = await ref.read(pdfBillServiceProvider).saveTempPdf(
          vendor: vendor,
          customer: customer,
          bill: bill,
          deliveries: deliveries,
        );
    final channel = ref.read(billShareChannelProvider);
    final apps = await channel.getInstalledWhatsAppApps();
    if (apps.isNotEmpty) {
      await channel.sendPdf(filePath: file.path, packageName: apps.first, phone: customer.phone);
    } else {
      await Share.shareXFiles([XFile(file.path)], text: 'Water bill for ${customer.name}');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final billsAsync = ref.watch(billsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('PDF Bills & Invoices')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _generateBill(context, ref),
        icon: const Icon(Icons.picture_as_pdf),
        label: const Text('Generate Bill'),
      ),
      body: billsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (bills) => ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
          itemCount: bills.length,
          itemBuilder: (_, i) {
            final b = bills[i];
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                title: Text(b.customerName, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${b.periodStart} to ${b.periodEnd} • ${b.status.label}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      AppFormatters.currency(b.totalAmount),
                      style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryBlue),
                    ),
                    IconButton(
                      tooltip: 'Print / Preview PDF',
                      icon: const Icon(Icons.print_outlined),
                      onPressed: () async {
                        final vendor = await ref.read(waterRepositoryProvider).getVendor();
                        final customers = await ref.read(waterRepositoryProvider).getCustomers();
                        final cust = customers.where((c) => c.id == b.customerId).firstOrNull;
                        if (cust == null) return;
                        final dels = await ref.read(waterRepositoryProvider).getDeliveries(customerId: cust.id);
                        await Printing.layoutPdf(
                          onLayout: (_) => ref.read(pdfBillServiceProvider).buildBillBytes(
                                vendor: vendor,
                                customer: cust,
                                bill: b,
                                deliveries: dels,
                              ),
                        );
                      },
                    ),
                    IconButton(
                      tooltip: 'Share on WhatsApp',
                      icon: const Icon(Icons.share, color: AppTheme.successGreen),
                      onPressed: () => _shareOnWhatsApp(context, ref, b.id),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
