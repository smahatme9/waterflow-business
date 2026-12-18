import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/group_model.dart';
import '../../data/repositories/providers.dart';

class GroupsScreen extends ConsumerWidget {
  const GroupsScreen({super.key});

  Future<void> _showAddDialog(BuildContext context, WidgetRef ref) async {
    final result = await showDialog<_AddGroupResult>(
      context: context,
      builder: (_) => const _AddGroupDialog(),
    );
    if (result == null || !context.mounted || result.name.isEmpty) return;

    try {
      await ref.read(waterRepositoryProvider).saveGroup(
            GroupModel(
              id: 'grp_${DateTime.now().millisecondsSinceEpoch}',
              name: result.name,
              area: result.area,
              defaultRate: result.defaultRate,
            ),
          );
      if (context.mounted) triggerRefresh(ref);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not save group: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupsAsync = ref.watch(groupsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Route Groups')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddDialog(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('New Group'),
      ),
      body: groupsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (groups) => ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
          itemCount: groups.length,
          itemBuilder: (_, i) {
            final g = groups[i];
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.groups),
                title: Text(g.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${g.area} • Default ₹${g.defaultRate.toStringAsFixed(0)}'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    try {
                      await ref.read(waterRepositoryProvider).deleteGroup(g.id);
                      if (context.mounted) triggerRefresh(ref);
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Delete failed: $e')),
                        );
                      }
                    }
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AddGroupResult {
  final String name;
  final String area;
  final double defaultRate;
  const _AddGroupResult({
    required this.name,
    required this.area,
    required this.defaultRate,
  });
}

class _AddGroupDialog extends StatefulWidget {
  const _AddGroupDialog();

  @override
  State<_AddGroupDialog> createState() => _AddGroupDialogState();
}

class _AddGroupDialogState extends State<_AddGroupDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _areaCtrl;
  late final TextEditingController _rateCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController();
    _areaCtrl = TextEditingController();
    _rateCtrl = TextEditingController(text: '30');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _areaCtrl.dispose();
    _rateCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Route / Area Group'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Group Name')),
            const SizedBox(height: 8),
            TextField(controller: _areaCtrl, decoration: const InputDecoration(labelText: 'Area / Landmark')),
            const SizedBox(height: 8),
            TextField(controller: _rateCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Default Rate (₹)')),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            Navigator.pop(
              context,
              _AddGroupResult(
                name: _nameCtrl.text.trim(),
                area: _areaCtrl.text.trim(),
                defaultRate: double.tryParse(_rateCtrl.text.trim()) ?? 30,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
