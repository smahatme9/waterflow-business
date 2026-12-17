import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/enums.dart';
import '../../data/models/vendor_model.dart';
import '../../data/repositories/providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _editPlantProfile(BuildContext context, WidgetRef ref, VendorModel? existing) async {
    final nameCtrl = TextEditingController(text: existing?.businessName ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final upiCtrl = TextEditingController(text: existing?.upiId ?? '');
    final addressCtrl = TextEditingController(text: existing?.address ?? '');
    final cityCtrl = TextEditingController(text: existing?.city ?? '');
    final stateCtrl = TextEditingController(text: existing?.state ?? 'Maharashtra');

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
      final updated = (existing ??
              VendorModel(
                id: vendorId,
                businessName: nameCtrl.text.trim(),
                ownerName: 'Owner',
                phone: phoneCtrl.text.trim(),
                upiId: upiCtrl.text.trim(),
                address: addressCtrl.text.trim(),
                state: stateCtrl.text.trim(),
                city: cityCtrl.text.trim(),
                createdAt: DateTime.now().millisecondsSinceEpoch,
              ))
          .copyWith(
        businessName: nameCtrl.text.trim(),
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
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(AppConstants.prefLastRole);
    await prefs.remove(AppConstants.prefVendorId);
    await prefs.remove(AppConstants.prefRefId);
    await prefs.remove(AppConstants.prefPlantCode);
    await prefs.remove(AppConstants.prefSubActive);
    await prefs.remove(AppConstants.prefSubExpiresAt);
    ref.read(isAuthenticatedProvider.notifier).state = false;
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
