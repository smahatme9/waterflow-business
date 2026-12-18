import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/services/account_provision_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/enums.dart';
import '../../data/models/vendor_model.dart';
import '../../data/repositories/providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _editPlantProfile(BuildContext context, WidgetRef ref, VendorModel? existing) async {
    final nameCtrl = TextEditingController(text: existing?.businessName ?? '');
    final ownerCtrl = TextEditingController(text: existing?.ownerName ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final upiCtrl = TextEditingController(text: existing?.upiId ?? '');
    final addressCtrl = TextEditingController(text: existing?.address ?? '');
    final cityCtrl = TextEditingController(text: existing?.city ?? '');
    final stateCtrl = TextEditingController(text: existing?.state ?? 'Maharashtra');
    try {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Plant Profile'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Business / Plant Name *')),
              const SizedBox(height: 8),
              TextField(controller: ownerCtrl, decoration: const InputDecoration(labelText: 'Owner Name')),
              const SizedBox(height: 8),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone Number')),
              const SizedBox(height: 8),
              TextField(controller: upiCtrl, decoration: const InputDecoration(labelText: 'UPI ID (for PDF QR)')),
              const SizedBox(height: 8),
              TextField(controller: addressCtrl, decoration: const InputDecoration(labelText: 'Address')),
              const SizedBox(height: 8),
              TextField(controller: cityCtrl, decoration: const InputDecoration(labelText: 'City')),
              const SizedBox(height: 8),
              TextField(controller: stateCtrl, decoration: const InputDecoration(labelText: 'State')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );

    if (ok != true || nameCtrl.text.trim().isEmpty) return;
    try {
      final vendorId = ref.read(activeVendorIdProvider);
      final ownerName = ownerCtrl.text.trim().isNotEmpty ? ownerCtrl.text.trim() : (existing?.ownerName ?? 'Owner');
      final updated = (existing ??
              VendorModel(
                id: vendorId,
                businessName: nameCtrl.text.trim(),
                ownerName: ownerName,
                phone: phoneCtrl.text.trim(),
                upiId: upiCtrl.text.trim(),
                address: addressCtrl.text.trim(),
                state: stateCtrl.text.trim(),
                city: cityCtrl.text.trim(),
                createdAt: DateTime.now().millisecondsSinceEpoch,
              ))
          .copyWith(
        businessName: nameCtrl.text.trim(),
        ownerName: ownerName,
        phone: phoneCtrl.text.trim(),
        upiId: upiCtrl.text.trim(),
        address: addressCtrl.text.trim(),
        city: cityCtrl.text.trim(),
        state: stateCtrl.text.trim(),
      );
      await ref.read(waterRepositoryProvider).saveVendor(updated);
      triggerRefresh(ref);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Plant profile updated.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not save profile: $e')),
        );
      }
    }
    } finally {
      nameCtrl.dispose();
      ownerCtrl.dispose();
      phoneCtrl.dispose();
      upiCtrl.dispose();
      addressCtrl.dispose();
      cityCtrl.dispose();
      stateCtrl.dispose();
    }
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    await AccountProvisionService.signOutAndClearSession(ref);
    if (context.mounted) context.go('/auth');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(userRoleProvider);
    final vendor = ref.watch(vendorProvider).valueOrNull;
    final expiryText = (vendor != null && vendor.expiresAt > 0)
        ? AppFormatters.displayDate(DateTime.fromMillisecondsSinceEpoch(vendor.expiresAt))
        : '—';

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.store),
              title: Text(vendor?.businessName.isNotEmpty == true ? vendor!.businessName : 'WaterFlow Business'),
              subtitle: Text(
                '${vendor?.city ?? ''}${vendor?.state.isNotEmpty == true ? ', ${vendor!.state}' : ''} • Ph: ${vendor?.phone.isNotEmpty == true ? vendor!.phone : 'Not set'}\nUPI: ${vendor?.upiId.isNotEmpty == true ? vendor!.upiId : 'Not set'}',
              ),
              isThreeLine: true,
              trailing: role == UserRole.vendor
                  ? IconButton(
                      tooltip: 'Edit Plant Profile',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _editPlantProfile(context, ref, vendor),
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.verified_outlined),
              title: Text('Plan: ${vendor?.planLabel ?? 'Trial'}'),
              subtitle: Text('Plant Code: ${vendor?.plantCode.isNotEmpty == true ? vendor!.plantCode : '—'} • Expires: $expiryText'),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('Active Role'),
              trailing: Text(role.label),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => _signOut(context, ref),
            icon: const Icon(Icons.logout),
            label: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }
}
