import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/phone_validator.dart';
import '../../data/models/enums.dart';
import '../../data/models/staff_model.dart';
import '../../data/repositories/providers.dart';

class StaffScreen extends ConsumerStatefulWidget {
  const StaffScreen({super.key});

  @override
  ConsumerState<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends ConsumerState<StaffScreen> {
  bool _busy = false;

  String _generatePin() => '${1000 + Random().nextInt(9000)}';

  Future<void> _shareLoginOnWhatsApp(StaffModel s) async {
    final phone = AppFormatters.normalizePhone(s.phone);
    if (phone.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Staff mobile number is invalid.')),
      );
      return;
    }
    final msg = Uri.encodeComponent(
      'Hello ${s.name},\n'
      'Your WaterFlow Business delivery staff login is ready!\n\n'
      'Mobile: ${s.phone}\n'
      '4-Digit PIN: ${s.pin.isNotEmpty ? s.pin : 'Ask Owner'}\n\n'
      'Open WaterFlow Business > Staff / Customer tab > Enter your Mobile Number and 4-Digit PIN to login.',
    );
    await launchUrl(Uri.parse('https://wa.me/$phone?text=$msg'), mode: LaunchMode.externalApplication);
  }

  Future<void> _staffDialog({StaffModel? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final vehicleCtrl = TextEditingController(text: existing?.assignedVehicle ?? '');
    final pinCtrl = TextEditingController(
      text: (existing?.pin.length == 4) ? existing!.pin : _generatePin(),
    );
    String? dialogError;
    try {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(existing == null ? 'Add Delivery Staff' : 'Edit Delivery Staff'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Name *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  enabled: existing == null,
                  decoration: InputDecoration(
                    labelText: '10-digit Mobile *',
                    helperText: existing != null ? 'Mobile number is tied to login' : null,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: vehicleCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Vehicle Number'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: pinCtrl,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        decoration: const InputDecoration(
                          labelText: '4-Digit Login PIN *',
                          counterText: '',
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Generate PIN',
                      onPressed: () => setLocal(() => pinCtrl.text = _generatePin()),
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                if (dialogError != null) ...[
                  const SizedBox(height: 8),
                  Text(dialogError!, style: const TextStyle(color: AppTheme.dangerRed, fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                final rawDigits = phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
                final digits = rawDigits.length > 10 ? rawDigits.substring(rawDigits.length - 10) : rawDigits;
                final pin = pinCtrl.text.trim();
                if (nameCtrl.text.trim().isEmpty) {
                  setLocal(() => dialogError = 'Staff name is required.');
                  return;
                }
                if (digits.length != 10) {
                  setLocal(() => dialogError = 'Enter a valid 10-digit mobile number.');
                  return;
                }
                if (pin.length != 4 || int.tryParse(pin) == null) {
                  setLocal(() => dialogError = 'PIN must be exactly 4 digits.');
                  return;
                }
                if (existing == null) {
                  final dupError = PhoneValidator.findPlantDuplicate(
                    phone: digits,
                    staffList: ref.read(staffProvider).valueOrNull ?? [],
                    customerList: ref.read(customersProvider).valueOrNull ?? [],
                  );
                  if (dupError != null) {
                    setLocal(() => dialogError = dupError);
                    return;
                  }
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (ok != true) return;

    final rawDigits = phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    final digits = rawDigits.length > 10 ? rawDigits.substring(rawDigits.length - 10) : rawDigits;
    final pin = pinCtrl.text.trim();
    final staffId = existing?.id ?? 'staff_${DateTime.now().millisecondsSinceEpoch}';
    final isActive = existing?.isActive ?? true;
    final vendorId = ref.read(activeVendorIdProvider);
    final isDemo = ref.read(demoModeProvider);

    setState(() => _busy = true);
    try {
      // Fresh repo check before provisioning new staff (BUG-08)
      if (existing == null) {
        final repo = ref.read(waterRepositoryProvider);
        final staffList = await repo.getStaff();
        final customerList = await repo.getCustomers();
        final dupError = PhoneValidator.findPlantDuplicate(
          phone: digits,
          staffList: staffList,
          customerList: customerList,
        );
        if (dupError != null) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(backgroundColor: AppTheme.dangerRed, content: Text(dupError)),
            );
          }
          return;
        }
      }

      final authUid = await ref.read(accountProvisionServiceProvider).provisionStaffOrCustomer(
            role: UserRole.staff,
            vendorId: vendorId,
            refId: staffId,
            phone: digits,
            pin: pin,
            previousPin: existing?.pin ?? '',
            active: isActive,
            isDemo: isDemo,
          );

      await ref.read(waterRepositoryProvider).saveStaff(
            StaffModel(
              id: staffId,
              name: nameCtrl.text.trim(),
              phone: digits,
              role: existing?.role ?? 'delivery',
              assignedVehicle: vehicleCtrl.text.trim(),
              assignedGroupId: existing?.assignedGroupId ?? '',
              pin: pin,
              loginEnabled: isActive,
              isActive: isActive,
              authUid: authUid,
            ),
          );
      triggerRefresh(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              existing == null
                  ? 'Staff "${nameCtrl.text.trim()}" added! Login ready with $digits / PIN $pin.'
                  : 'Staff "${nameCtrl.text.trim()}" updated.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not save staff: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    } finally {
      nameCtrl.dispose();
      phoneCtrl.dispose();
      vehicleCtrl.dispose();
      pinCtrl.dispose();
    }
  }

  Future<void> _toggleActive(StaffModel s, bool active) async {
    setState(() => _busy = true);
    try {
      final repo = ref.read(waterRepositoryProvider);
      await repo.saveStaff(s.copyWith(isActive: active, loginEnabled: active));
      if (s.authUid.isNotEmpty) {
        await repo.setUserActive(s.authUid, active);
      }
      triggerRefresh(ref);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not update status: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteStaff(StaffModel s) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Staff?'),
        content: Text(
          'Permanently delete staff "${s.name}" (${s.phone}) and disable their login profile?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      final repo = ref.read(waterRepositoryProvider);
      await repo.deleteStaff(s.id);
      if (s.authUid.isNotEmpty) {
        await repo.deleteUserProfile(s.authUid);
      }
      triggerRefresh(ref);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not delete staff: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final staffList = ref.watch(staffProvider).valueOrNull ?? [];
    final deliveries = ref.watch(deliveriesProvider).valueOrNull ?? [];

    return Scaffold(
      appBar: AppBar(title: const Text('Delivery Staff')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : () => _staffDialog(),
        icon: _busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.person_add),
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
                            Text(
                              s.name,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${s.phone} • ${s.assignedVehicle.isNotEmpty ? s.assignedVehicle : 'No vehicle'}',
                              style: const TextStyle(fontSize: 12),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              'PIN: ${s.pin.isNotEmpty ? s.pin : '—'} • $count trips',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: s.isActive,
                        onChanged: _busy ? null : (v) => _toggleActive(s, v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        TextButton.icon(
                          onPressed: _busy ? null : () => _staffDialog(existing: s),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: const Text('Edit'),
                        ),
                        TextButton.icon(
                          onPressed: () => _shareLoginOnWhatsApp(s),
                          icon: const Icon(Icons.chat, size: 16),
                          label: const Text('Share Login'),
                        ),
                        IconButton(
                          tooltip: 'Delete Staff',
                          icon: const Icon(Icons.delete_outline, size: 20),
                          onPressed: _busy ? null : () => _deleteStaff(s),
                        ),
                      ],
                    ),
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
