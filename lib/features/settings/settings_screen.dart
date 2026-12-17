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

  Future<void> _editPlantProfileDialog(
    BuildContext context,
    WidgetRef ref,
    VendorModel? current,
  ) async {
    final bizCtrl = TextEditingController(text: current?.businessName ?? '');
    final ownerCtrl = TextEditingController(text: current?.ownerName ?? '');
    final phoneCtrl = TextEditingController(text: current?.phone ?? '');
    final upiCtrl = TextEditingController(text: current?.upiId ?? '');
    final addrCtrl = TextEditingController(text: current?.address ?? '');
    final cityCtrl = TextEditingController(text: current?.city ?? '');
    final stateCtrl = TextEditingController(text: current?.state ?? 'Maharashtra');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Plant Profile'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: bizCtrl, decoration: const InputDecoration(labelText: 'Business / Plant Name')),
              const SizedBox(height: 8),
              TextField(controller: ownerCtrl, decoration: const InputDecoration(labelText: 'Owner Name')),
              const SizedBox(height: 8),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone Number')),
              const SizedBox(height: 8),
              TextField(controller: upiCtrl, decoration: const InputDecoration(labelText: 'UPI ID (for PDF Bills)')),
              const SizedBox(height: 8),
              TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'Address')),
              const SizedBox(height: 8),
              TextField(controller: cityCtrl, decoration: const InputDecoration(labelText: 'City')),
              const SizedBox(height: 8),
              TextField(controller: stateCtrl, decoration: const InputDecoration(labelText: 'State')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save Profile')),
        ],
      ),
    );
    if (ok != true) return;

    try {
      final vendorId = current?.id ?? ref.read(activeVendorIdProvider);
      final updated = (current ??
              VendorModel(
                id: vendorId,
                businessName: '',
                ownerName: '',
                phone: '',
                upiId: '',
                address: '',
                state: 'Maharashtra',
                city: '',
                createdAt: DateTime.now().millisecondsSinceEpoch,
              ))
          .copyWith(
        businessName: bizCtrl.text.trim(),
        ownerName: ownerCtrl.text.trim(),
        phone: phoneCtrl.text.trim(),
        upiId: upiCtrl.text.trim(),
        address: addrCtrl.text.trim(),
        city: cityCtrl.text.trim(),
        state: stateCtrl.text.trim(),
      );
      await ref
          .read(waterRepositoryProvider)
          .saveVendor(updated)
          .timeout(const Duration(seconds: 12));
      triggerRefresh(ref);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Plant profile updated.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not update profile: $e')),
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
    await prefs.remove(AppConstants.prefLastRefId);
    await prefs.remove(AppConstants.prefAuthUid);
    await prefs.remove(AppConstants.prefPlantCode);
    ref.read(isAuthenticatedProvider.notifier).state = false;
    ref.read(accessStatusProvider.notifier).state = 'active';
    ref.read(activeRefIdProvider.notifier).state = '';
    if (context.mounted) context.go('/auth');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(userRoleProvider);
    final vendor = ref.watch(vendorProvider).valueOrNull;
    final expiryText = (vendor != null && vendor.expiresAt > 0)
        ? AppFormatters.displayDate(DateTime.fromMillisecondsSinceEpoch(vendor.expiresAt))
        : 'Active';

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.store),
                title: Text(vendor?.businessName.isNotEmpty == true ? vendor!.businessName : 'WaterFlow Business'),
                subtitle: Text(
                  '${vendor?.city ?? ''}${vendor?.state.isNotEmpty == true ? ', ${vendor!.state}' : ''}\nUPI: ${vendor?.upiId.isNotEmpty == true ? vendor!.upiId : 'Not set'} • Ph: ${vendor?.phone.isNotEmpty == true ? vendor!.phone : 'Not set'}',
                ),
                isThreeLine: true,
                trailing: role == UserRole.vendor || role == UserRole.admin
                    ? TextButton(
                        onPressed: () => _editPlantProfileDialog(context, ref, vendor),
                        child: const Text('Edit'),
                      )
                    : null,
              ),
            ),
            if (vendor != null && role == UserRole.vendor) ...[
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.workspace_premium_outlined),
                  title: Text('Plant Code: ${vendor.plantCode.isNotEmpty ? vendor.plantCode : '-'}'),
                  subtitle: Text('Plan: ${vendor.plan} • Expires: $expiryText'),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('Active Role'),
                trailing: Text(role.label),
              ),
            ),
            if (role == UserRole.admin) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => context.go('/admin'),
                icon: const Icon(Icons.admin_panel_settings_outlined),
                label: const Text('Open Master Admin Panel'),
              ),
            ],
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => _signOut(context, ref),
              icon: const Icon(Icons.logout),
              label: const Text('Sign Out'),
            ),
          ],
        ),
      ),
    );
  }
}
