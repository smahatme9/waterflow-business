import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/balance_calculator.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/models/bill_model.dart';
import '../../data/models/enums.dart';
import '../../data/repositories/providers.dart';

class BillingScreen extends ConsumerStatefulWidget {
  const BillingScreen({super.key});

  @override
  ConsumerState<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends ConsumerState<BillingScreen> {
  final Set<String> _busyBillIds = {};

  Future<void> _generateBill() async {
    final customers = ref.read(customersProvider).valueOrNull ?? [];
    final allDeliveries = ref.read(deliveriesProvider).valueOrNull ?? [];
    if (customers.isEmpty) return;

    var selected = customers.first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Generate Monthly PDF Bill'),
          content: DropdownButtonFormField(
            isExpanded: true,
            value: selected,
            decoration: const InputDecoration(labelText: 'Customer'),
            items: customers
                .map((c) => DropdownMenuItem(
                      value: c,
                      child: Text(c.name, overflow: TextOverflow.ellipsis),
                    ))
                .toList(),
            onChanged: (v) {
              if (v != null) setLocal(() => selected = v);
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Generate')),
          ],
        ),
      ),
    );

    if (ok != true || !mounted) return;
    try {
      final repo = ref.read(waterRepositoryProvider);
      final now = DateTime.now();
      final monthStart = AppFormatters.dateKey(DateTime(now.year, now.month, 1));
      final end = AppFormatters.dateKey(now);

      // Step 3: a new bill starts the day after this customer's latest bill of
      // the month, so two bills can never overlap (same deliveries billed twice).
      final existingBills = await repo.getBills(customerId: selected.id);
      final start = BalanceCalculator.nextBillStart(
        bills: existingBills,
        customerId: selected.id,
        monthStart: monthStart,
      );
      if (start.compareTo(end) > 0) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '"${selected.name}" is already billed up to $end. Delete the latest bill first if you need to generate it again.',
            ),
          ),
        );
        return;
      }
      // Safety net (e.g. a bill created from another phone a moment ago).
      final overlap = BalanceCalculator.findOverlappingBill(
        existingBills,
        customerId: selected.id,
        periodStart: start,
        periodEnd: end,
      );
      if (overlap != null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'An existing bill (${overlap.periodStart} to ${overlap.periodEnd}) overlaps this period. Refresh and try again.',
            ),
          ),
        );
        return;
      }
      final billId = 'bill_${now.millisecondsSinceEpoch}';

      final bill = BalanceCalculator.computeBill(
        id: billId,
        customer: selected,
        deliveries: allDeliveries,
        periodStart: start,
        periodEnd: end,
        createdAt: now.millisecondsSinceEpoch,
      );
      await repo.saveBill(bill);
      triggerRefresh(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Bill generated for ${bill.periodStart} to ${bill.periodEnd}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not generate bill: $e')),
        );
      }
    }
  }

  Future<void> _previewPdf(BillModel bill) async {
    try {
      final repo = ref.read(waterRepositoryProvider);
      final vendor = await repo.getVendor();
      final cust = await repo.getCustomerById(bill.customerId);
      if (cust == null) return;
      final allDels = await repo.getDeliveries(customerId: cust.id);
      final periodDels = BalanceCalculator.deliveriesForBillPeriod(allDels, bill);
      await Printing.layoutPdf(
        onLayout: (_) => ref.read(pdfBillServiceProvider).buildBillBytes(
              vendor: vendor,
              customer: cust,
              bill: bill,
              deliveries: periodDels,
            ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not preview PDF: $e')),
        );
      }
    }
  }

  Future<void> _shareOnWhatsApp(BillModel bill) async {
    try {
      final repo = ref.read(waterRepositoryProvider);
      final vendor = await repo.getVendor();
      final customer = await repo.getCustomerById(bill.customerId);
      if (customer == null) return;
      final allDels = await repo.getDeliveries(customerId: customer.id);
      final periodDels = BalanceCalculator.deliveriesForBillPeriod(allDels, bill);

      final file = await ref.read(pdfBillServiceProvider).saveTempPdf(
            vendor: vendor,
            customer: customer,
            bill: bill,
            deliveries: periodDels,
          );
      final channel = ref.read(billShareChannelProvider);
      final apps = await channel.getInstalledWhatsAppApps();
      if (apps.isNotEmpty) {
        await channel.sendPdf(filePath: file.path, packageName: apps.first, phone: customer.phone);
      } else {
        await Share.shareXFiles([XFile(file.path)], text: 'Water bill for ${customer.name}');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not share bill: $e')),
        );
      }
    }
  }

  Future<void> _markPaid(BillModel bill) async {
    if (_busyBillIds.contains(bill.id)) return;

    // Step 3: confirm first, and warn when the customer's live due is already
    // lower than this bill's unpaid amount (they may have paid via a delivery).
    final unpaid = BalanceCalculator.billUnpaidDelta(bill);
    double? due;
    try {
      due = (await ref.read(waterRepositoryProvider).getCustomerById(bill.customerId))?.dueAmount;
    } catch (_) {}
    if (!mounted) return;
    final dueNow = due;
    final String message;
    if (dueNow != null && dueNow < unpaid - 0.005) {
      message = 'The customer\'s current due is ${AppFormatters.currency(dueNow)}, but this bill has '
          '${AppFormatters.currency(unpaid)} unpaid. They may already have paid through a delivery entry. '
          'Marking it paid will take the due down to ${AppFormatters.currency(dueNow - unpaid)}.';
    } else {
      message = 'Mark this bill as paid? ${bill.customerName}\'s due will reduce by '
          '${AppFormatters.currency(unpaid)}.';
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mark Bill Paid?'),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Mark Paid')),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busyBillIds.contains(bill.id)) return;
    setState(() => _busyBillIds.add(bill.id));
    try {
      await ref.read(waterRepositoryProvider).markBillPaid(bill);
      triggerRefresh(ref);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Update failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyBillIds.remove(bill.id));
    }
  }

  Future<void> _confirmAndDeleteBill(BillModel bill) async {
    if (_busyBillIds.contains(bill.id)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Bill?'),
        content: Text(
          'Permanently delete the bill for "${bill.customerName}" (${bill.periodStart} to ${bill.periodEnd}, ${AppFormatters.currency(bill.totalAmount)})?'
          '${bill.status == BillStatus.paid ? '\n\nThis bill was already marked Paid. Generating it again can let the same amount be settled twice.' : ''}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busyBillIds.contains(bill.id)) return;
    setState(() => _busyBillIds.add(bill.id));
    try {
      await ref.read(waterRepositoryProvider).deleteBill(bill.id);
      triggerRefresh(ref);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Delete failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyBillIds.remove(bill.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(userRoleProvider);
    final refId = ref.watch(currentRefIdProvider);
    final billsAsync = ref.watch(billsProvider);
    final customers = ref.watch(customersProvider).valueOrNull ?? [];
    final currentCustomerId = role == UserRole.customer
        ? (refId.isNotEmpty ? refId : (customers.isNotEmpty ? customers.first.id : null))
        : null;

    return Scaffold(
      appBar: AppBar(title: Text(role == UserRole.customer ? 'My PDF Bills' : 'PDF Bills & Invoices')),
      // Only the owner can write bills (database rules); staff would just get
      // a permission-denied error, so don't offer the button.
      floatingActionButton: role != UserRole.vendor
          ? null
          : FloatingActionButton.extended(
              onPressed: _generateBill,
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
              final isBusy = _busyBillIds.contains(b.id);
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
                              onPressed: isBusy ? null : () => _markPaid(b),
                              icon: isBusy
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.check_circle_outline, size: 16),
                              label: const Text('Mark Paid'),
                            ),
                          IconButton(
                            tooltip: 'Print / Preview PDF',
                            icon: const Icon(Icons.print_outlined),
                            onPressed: () => _previewPdf(b),
                          ),
                          IconButton(
                            tooltip: 'Share on WhatsApp',
                            icon: const Icon(Icons.share, color: AppTheme.successGreen),
                            onPressed: () => _shareOnWhatsApp(b),
                          ),
                          if (role == UserRole.vendor)
                            IconButton(
                              tooltip: 'Delete Bill',
                              icon: const Icon(Icons.delete_outline, color: AppTheme.dangerRed),
                              onPressed: isBusy ? null : () => _confirmAndDeleteBill(b),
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
