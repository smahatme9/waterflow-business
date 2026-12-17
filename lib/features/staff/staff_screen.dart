import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/staff_model.dart';
import '../../data/repositories/providers.dart';

class StaffScreen extends ConsumerWidget {
  const StaffScreen({super.key});

  String _generatePin() => '${1000 + Random().nextInt(9000)}';

  Future<void> _shareLoginOnWhatsApp(BuildContext context, WidgetRef ref, StaffModel s) async {
    final phone = AppFormatters.normalizePhone(s.phone);
    if (phone.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Staff mobile number is invalid.')),
      );
      return;
    }
    final vendor = ref.read(vendorProvider).valueOrNull;
    final code = vendor?.plantCode.isNotEmpty == true ? vendor!.plantCode : ref.read(plantCodeProvider);
    final msg = Uri.encodeComponent(
      'Hello ${s.name},\n'
      'Your WaterFlow Business delivery staff login is ready!\n\n'
      'Plant Code: ${code.isNotEmpty ? code : '-'}\n'
      'Mobile: ${s.phone}\n'
      '4-Digit PIN: ${s.pin.isNotEmpty ? s.pin : 'Ask Owner'}\n\n'
      'Open WaterFlow Business > Staff / Customer tab > Enter details above to start deliveries.',
    );
    await launchUrl(Uri.parse('https://wa.me/$phone?text=$msg'), mode: LaunchMode.externalApplication);
  }

  Future<void> _addStaffDialog(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final vehicleCtrl = TextEditingController();
    final pinCtrl = TextEditingController(text: _generatePin());

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Delivery Staff'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Name *')),
              const SizedBox(height: 8),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: '10-digit Mobile *')),
              const SizedBox(height: 8),
              TextField(controller: vehicleCtrl, decoration: const InputDecoration(labelText: 'Vehicle Number')),
              const SizedBox(height: 8),
              TextField(
                controller: pinCtrl,
                keyboardType: TextInputType.number,
                maxLength: 4,
                decoration: const InputDecoration(labelText: '4-Digit Login PIN', counterText: ''),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty && phoneCtrl.text.trim().length >= 10) {
      final pin = pinCtrl.text.trim().length == 4 ? pinCtrl.text.trim() : _generatePin();
      await ref.read(waterRepositoryProvider).saveStaff(
            StaffModel(
              id: 'staff_${DateTime.now().millisecondsSinceEpoch}',
              name: nameCtrl.text.trim(),
              phone: phoneCtrl.text.trim(),
              assignedVehicle: vehicleCtrl.text.trim(),
              pin: pin,
              loginEnabled: true,
              isActive: true,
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
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const CircleAvatar(child: Icon(Icons.badge)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                            Text('${s.phone} • ${s.assignedVehicle.isNotEmpty ? s.assignedVehicle : 'No vehicle'}', style: const TextStyle(fontSize: 12)),
                            Text('PIN: ${s.pin.isNotEmpty ? s.pin : '—'} • $count trips', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                          ],
                        ),
                      ),
                      Switch(
                        value: s.isActive,
                        onChanged: (v) async {
                          await ref.read(waterRepositoryProvider).saveStaff(s.copyWith(isActive: v, loginEnabled: v));
                          triggerRefresh(ref);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton.icon(
                        onPressed: () => _shareLoginOnWhatsApp(context, ref, s),
                        icon: const Icon(Icons.chat, size: 16),
                        label: const Text('Share Login'),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: () async {
                          await ref.read(waterRepositoryProvider).deleteStaff(s.id);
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
      ),
    );
  }
}
