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
    final result = await showDialog<_PlantProfileResult>(
      context: context,
      builder: (_) => _EditPlantProfileDialog(existing: existing),
    );
    if (result == null || !context.mounted || result.businessName.isEmpty) return;

    try {
      final vendorId = ref.read(activeVendorIdProvider);
      final ownerName = result.ownerName.isNotEmpty ? result.ownerName : (existing?.ownerName ?? 'Owner');
      final updated = (existing ??
              VendorModel(
                id: vendorId,
                businessName: result.businessName,
                ownerName: ownerName,
                phone: result.phone,
                upiId: result.upiId,
                address: result.address,
                state: result.state,
                city: result.city,
                createdAt: DateTime.now().millisecondsSinceEpoch,
              ))
          .copyWith(
        businessName: result.businessName,
        ownerName: ownerName,
        phone: result.phone,
        upiId: result.upiId,
        address: result.address,
        city: result.city,
        state: result.state,
      );
      await ref.read(waterRepositoryProvider).saveVendor(updated);
      if (context.mounted) {
        triggerRefresh(ref);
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

class _PlantProfileResult {
  final String businessName;
  final String ownerName;
  final String phone;
  final String upiId;
  final String address;
  final String city;
  final String state;
  const _PlantProfileResult({
    required this.businessName,
    required this.ownerName,
    required this.phone,
    required this.upiId,
    required this.address,
    required this.city,
    required this.state,
  });
}

class _EditPlantProfileDialog extends StatefulWidget {
  final VendorModel? existing;
  const _EditPlantProfileDialog({this.existing});

  @override
  State<_EditPlantProfileDialog> createState() => _EditPlantProfileDialogState();
}

class _EditPlantProfileDialogState extends State<_EditPlantProfileDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _upiCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _cityCtrl;
  late final TextEditingController _stateCtrl;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.businessName ?? '');
    _ownerCtrl = TextEditingController(text: e?.ownerName ?? '');
    _phoneCtrl = TextEditingController(text: e?.phone ?? '');
    _upiCtrl = TextEditingController(text: e?.upiId ?? '');
    _addressCtrl = TextEditingController(text: e?.address ?? '');
    _cityCtrl = TextEditingController(text: e?.city ?? '');
    _stateCtrl = TextEditingController(text: e?.state ?? 'Maharashtra');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ownerCtrl.dispose();
    _phoneCtrl.dispose();
    _upiCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Plant Profile'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Business / Plant Name *')),
            const SizedBox(height: 8),
            TextField(controller: _ownerCtrl, decoration: const InputDecoration(labelText: 'Owner Name')),
            const SizedBox(height: 8),
            TextField(controller: _phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone Number')),
            const SizedBox(height: 8),
            TextField(controller: _upiCtrl, decoration: const InputDecoration(labelText: 'UPI ID (for PDF QR)')),
            const SizedBox(height: 8),
            TextField(controller: _addressCtrl, decoration: const InputDecoration(labelText: 'Address')),
            const SizedBox(height: 8),
            TextField(controller: _cityCtrl, decoration: const InputDecoration(labelText: 'City')),
            const SizedBox(height: 8),
            TextField(controller: _stateCtrl, decoration: const InputDecoration(labelText: 'State')),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            Navigator.pop(
              context,
              _PlantProfileResult(
                businessName: _nameCtrl.text.trim(),
                ownerName: _ownerCtrl.text.trim(),
                phone: _phoneCtrl.text.trim(),
                upiId: _upiCtrl.text.trim(),
                address: _addressCtrl.text.trim(),
                city: _cityCtrl.text.trim(),
                state: _stateCtrl.text.trim(),
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
