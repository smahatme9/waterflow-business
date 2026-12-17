import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/balance_calculator.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/models/enums.dart';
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
    final role = ref.watch(userRoleProvider);
    final billsAsync = ref.watch(billsProvider);
    final customers = ref.watch(customersProvider).valueOrNull ?? [];
    final currentCustomerId = (role == UserRole.customer && customers.isNotEmpty) ? customers.first.id : null;

    return Scaffold(
      appBar: AppBar(title: Text(role == UserRole.customer ? 'My PDF Bills' : 'PDF Bills & Invoices')),
      floatingActionButton: role == UserRole.customer
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _generateBill(context, ref),
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('Generate Bill'),
            ),
      body: billsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (allBills) {
          final bills = currentCustomerId == null
              ? allBills
              : allBills.where((b) => b.customerId == currentCustomerId).toList();
          if (bills.isEmpty) {
            return const EmptyState(
              icon: Icons.picture_as_pdf_outlined,
              title: 'No bills yet',
              message: 'Monthly invoices will appear here once generated.',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            itemCount: bills.length,
            itemBuilder: (_, i) {
              final b = bills[i];
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(b.customerName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                                const SizedBox(height: 2),
                                Text('${b.periodStart} to ${b.periodEnd} • ${b.status.label}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                              ],
                            ),
                          ),
                          Text(
                            AppFormatters.currency(b.totalAmount),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.primaryBlue),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (role == UserRole.vendor && b.status != BillStatus.paid)
                            FilledButton.tonalIcon(
                              onPressed: () async {
                                await ref.read(waterRepositoryProvider).saveBill(
                                      b.copyWith(paidAmount: b.totalAmount, status: BillStatus.paid),
                                    );
                                triggerRefresh(ref);
                              },
                              icon: const Icon(Icons.check_circle_outline, size: 16),
                              label: const Text('Mark Paid'),
                            ),
                          IconButton(
                            tooltip: 'Print / Preview PDF',
                            icon: const Icon(Icons.print_outlined),
                            onPressed: () async {
                              final vendor = await ref.read(waterRepositoryProvider).getVendor();
                              final custList = await ref.read(waterRepositoryProvider).getCustomers();
                              final cust = custList.where((c) => c.id == b.customerId).firstOrNull;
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
                          if (role == UserRole.vendor)
                            IconButton(
                              tooltip: 'Delete Bill',
                              icon: const Icon(Icons.delete_outline, color: AppTheme.dangerRed),
                              onPressed: () async {
                                await ref.read(waterRepositoryProvider).deleteBill(b.id);
                                triggerRefresh(ref);
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
