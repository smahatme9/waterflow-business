import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/amount_validator.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/expense_model.dart';
import '../../data/repositories/providers.dart';

class AccountingScreen extends ConsumerWidget {
  const AccountingScreen({super.key});

  Future<void> _addEntry(BuildContext context, WidgetRef ref, {required bool isIncome}) async {
    final result = await showDialog<_AccountingEntryResult>(
      context: context,
      builder: (_) => _AccountingEntryDialog(isIncome: isIncome),
    );
    if (result == null || !context.mounted || result.title.isEmpty) return;
    if (!AmountValidator.isValidEntryAmount(result.amount)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter an amount greater than 0.')),
      );
      return;
    }

    try {
      await ref.read(waterRepositoryProvider).saveExpense(
            ExpenseModel(
              id: 'exp_${DateTime.now().millisecondsSinceEpoch}',
              title: result.title,
              category: result.category,
              amount: result.amount,
              isIncome: isIncome,
              dateMs: DateTime.now().millisecondsSinceEpoch,
            ),
          );
      if (context.mounted) triggerRefresh(ref);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not save entry: $e')),
        );
      }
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
                          if (context.mounted) triggerRefresh(ref);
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

class _AccountingEntryResult {
  final String title;
  final String category;
  final double amount;
  const _AccountingEntryResult({
    required this.title,
    required this.category,
    required this.amount,
  });
}

class _AccountingEntryDialog extends StatefulWidget {
  final bool isIncome;
  const _AccountingEntryDialog({required this.isIncome});

  @override
  State<_AccountingEntryDialog> createState() => _AccountingEntryDialogState();
}

class _AccountingEntryDialogState extends State<_AccountingEntryDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _catCtrl;
  late final TextEditingController _amtCtrl;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController();
    _catCtrl = TextEditingController(text: widget.isIncome ? 'Bulk Order' : 'Operations');
    _amtCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _catCtrl.dispose();
    _amtCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.isIncome ? 'Add Income' : 'Add Expense'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _titleCtrl, decoration: const InputDecoration(labelText: 'Title')),
            const SizedBox(height: 8),
            TextField(controller: _catCtrl, decoration: const InputDecoration(labelText: 'Category')),
            const SizedBox(height: 8),
            TextField(controller: _amtCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (₹)')),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            Navigator.pop(
              context,
              _AccountingEntryResult(
                title: _titleCtrl.text.trim(),
                category: _catCtrl.text.trim(),
                amount: double.tryParse(_amtCtrl.text.trim()) ?? 0,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
