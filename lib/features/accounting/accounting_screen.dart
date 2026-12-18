import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/expense_model.dart';
import '../../data/repositories/providers.dart';

class AccountingScreen extends ConsumerWidget {
  const AccountingScreen({super.key});

  Future<void> _addEntry(BuildContext context, WidgetRef ref, {required bool isIncome}) async {
    final titleCtrl = TextEditingController();
    final catCtrl = TextEditingController(text: isIncome ? 'Bulk Order' : 'Operations');
    final amtCtrl = TextEditingController();
    try {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isIncome ? 'Add Income' : 'Add Expense'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title')),
              const SizedBox(height: 8),
              TextField(controller: catCtrl, decoration: const InputDecoration(labelText: 'Category')),
              const SizedBox(height: 8),
              TextField(controller: amtCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (₹)')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      try {
        await ref.read(waterRepositoryProvider).saveExpense(
              ExpenseModel(
                id: 'exp_${DateTime.now().millisecondsSinceEpoch}',
                title: titleCtrl.text.trim(),
                category: catCtrl.text.trim(),
                amount: double.tryParse(amtCtrl.text.trim()) ?? 0,
                isIncome: isIncome,
                dateMs: DateTime.now().millisecondsSinceEpoch,
              ),
            );
        triggerRefresh(ref);
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not save entry: $e')),
          );
        }
      }
    }
    } finally {
      titleCtrl.dispose();
      catCtrl.dispose();
      amtCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(expensesProvider).valueOrNull ?? [];
    final vendor = ref.watch(vendorProvider).valueOrNull;
    final income = entries.where((e) => e.isIncome).fold<double>(0, (s, e) => s + e.amount);
    final expense = entries.where((e) => !e.isIncome).fold<double>(0, (s, e) => s + e.amount);

    return Scaffold(
      appBar: AppBar(title: const Text('Accounting & UPI')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        const Text('Other Income'),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(AppFormatters.currency(income), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.successGreen)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        const Text('Total Expense'),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(AppFormatters.currency(expense), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.dangerRed)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: FilledButton.icon(onPressed: () => _addEntry(context, ref, isIncome: true), icon: const Icon(Icons.add), label: const Text('Add Income'))),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton.icon(onPressed: () => _addEntry(context, ref, isIncome: false), icon: const Icon(Icons.remove), label: const Text('Add Expense'))),
            ],
          ),
          if (vendor != null && vendor.upiId.isNotEmpty) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text('Business UPI QR (${vendor.upiId})', style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    QrImageView(
                      data: AppFormatters.buildUpiUri(upiId: vendor.upiId, payeeName: vendor.businessName, amount: 0),
                      size: 130,
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          for (final e in entries)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Icon(e.isIncome ? Icons.arrow_downward : Icons.arrow_upward, color: e.isIncome ? AppTheme.successGreen : AppTheme.dangerRed),
                title: Text(e.title),
                subtitle: Text(e.category),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(AppFormatters.currency(e.amount), style: const TextStyle(fontWeight: FontWeight.bold)),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 20),
                      onPressed: () async {
                        try {
                          await ref.read(waterRepositoryProvider).deleteExpense(e.id);
                          triggerRefresh(ref);
                        } catch (err) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Delete failed: $err')),
                            );
                          }
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
