import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/enums.dart';
import '../../data/models/maintenance_model.dart';
import '../../data/repositories/providers.dart';

class MaintenanceScreen extends ConsumerWidget {
  const MaintenanceScreen({super.key});

  Future<void> _addLog(BuildContext context, WidgetRef ref) async {
    final descCtrl = TextEditingController();
    final costCtrl = TextEditingController();
    var category = MaintenanceCategory.plant;
    try {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Log Maintenance'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<MaintenanceCategory>(
                  isExpanded: true,
                  value: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: MaintenanceCategory.values
                      .map((c) => DropdownMenuItem(
                            value: c,
                            child: Text(c.label, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => category = v);
                  },
                ),
                const SizedBox(height: 8),
                TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Description')),
                const SizedBox(height: 8),
                TextField(controller: costCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Cost (₹)')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok == true && descCtrl.text.trim().isNotEmpty) {
      try {
        await ref.read(waterRepositoryProvider).saveMaintenance(
              MaintenanceModel(
                id: 'mnt_${DateTime.now().millisecondsSinceEpoch}',
                category: category,
                description: descCtrl.text.trim(),
                cost: double.tryParse(costCtrl.text.trim()) ?? 0,
                dateMs: DateTime.now().millisecondsSinceEpoch,
              ),
            );
        triggerRefresh(ref);
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not save maintenance log: $e')),
          );
        }
      }
    }
    } finally {
      descCtrl.dispose();
      costCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logs = ref.watch(maintenanceProvider).valueOrNull ?? [];
    return Scaffold(
      appBar: AppBar(title: const Text('Plant & Vehicle Maintenance')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addLog(context, ref),
        icon: const Icon(Icons.build),
        label: const Text('Add Log'),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
        itemCount: logs.length,
        itemBuilder: (_, i) {
          final m = logs[i];
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Icon(m.category == MaintenanceCategory.plant ? Icons.factory : Icons.directions_car),
              title: Text(m.description, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${m.category.label} • ${AppFormatters.displayDate(DateTime.fromMillisecondsSinceEpoch(m.dateMs))}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(AppFormatters.currency(m.cost), style: const TextStyle(fontWeight: FontWeight.bold)),
                  IconButton(
                    tooltip: 'Delete Log',
                    icon: const Icon(Icons.delete_outline, color: AppTheme.dangerRed, size: 20),
                    onPressed: () async {
                      try {
                        await ref.read(waterRepositoryProvider).deleteMaintenance(m.id);
                        triggerRefresh(ref);
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Delete failed: $e')),
                          );
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
