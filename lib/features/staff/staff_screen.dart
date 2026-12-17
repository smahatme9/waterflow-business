import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/staff_model.dart';
import '../../data/repositories/providers.dart';

class StaffScreen extends ConsumerWidget {
  const StaffScreen({super.key});

  Future<void> _addStaffDialog(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final vehicleCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Delivery Staff'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Name')),
              const SizedBox(height: 8),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone')),
              const SizedBox(height: 8),
              TextField(controller: vehicleCtrl, decoration: const InputDecoration(labelText: 'Vehicle Number')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      await ref.read(waterRepositoryProvider).saveStaff(
            StaffModel(
              id: 'staff_${DateTime.now().millisecondsSinceEpoch}',
              name: nameCtrl.text.trim(),
              phone: phoneCtrl.text.trim(),
              assignedVehicle: vehicleCtrl.text.trim(),
            ),
          );
      triggerRefresh(ref);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staffList = ref.watch(staffProvider).valueOrNull ?? [];
    final deliveries = ref.watch(deliveriesProvider).valueOrNull ?? [];

    return Scaffold(
      appBar: AppBar(title: const Text('Delivery Staff')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addStaffDialog(context, ref),
        icon: const Icon(Icons.person_add),
        label: const Text('Add Staff'),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
        itemCount: staffList.length,
        itemBuilder: (_, i) {
          final s = staffList[i];
          final count = deliveries.where((d) => d.staffId == s.id).length;
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.badge)),
              title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${s.phone} • ${s.assignedVehicle}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('$count trips', style: const TextStyle(fontWeight: FontWeight.bold)),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20),
                    onPressed: () async {
                      await ref.read(waterRepositoryProvider).deleteStaff(s.id);
                      triggerRefresh(ref);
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
