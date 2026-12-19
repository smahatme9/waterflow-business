import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/phone_validator.dart';
import '../../data/models/customer_model.dart';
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
    final result = await showDialog<_StaffFormResult>(
      context: context,
      builder: (_) => _StaffFormDialog(
        existing: existing,
        initialPin: (existing?.pin.length == 4) ? existing!.pin : _generatePin(),
        generatePin: _generatePin,
        staffList: ref.read(staffProvider).valueOrNull ?? const [],
        customerList: ref.read(customersProvider).valueOrNull ?? const [],
      ),
    );
    if (result == null || !mounted) return;

    final digits = result.phoneDigits;
    final pin = result.pin;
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
              name: result.name,
              phone: digits,
              role: existing?.role ?? 'delivery',
              assignedVehicle: result.vehicle,
              assignedGroupId: existing?.assignedGroupId ?? '',
              pin: pin,
              loginEnabled: isActive,
              isActive: isActive,
              authUid: authUid,
            ),
          );
      if (mounted) {
        triggerRefresh(ref);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              existing == null
                  ? 'Staff "${result.name}" added! Login ready with $digits / PIN $pin.'
                  : 'Staff "${result.name}" updated.',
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
      final isDemo = ref.read(demoModeProvider);
      await repo.deleteStaff(s.id);
      if (s.authUid.isNotEmpty) {
        await repo.deleteUserProfile(s.authUid);
      }
      if (s.pin.length == 4 && s.phone.trim().isNotEmpty) {
        await ref.read(accountProvisionServiceProvider).deleteStaffOrCustomerAuth(
              phone: s.phone,
              pin: s.pin,
              isDemo: isDemo,
            );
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


class _StaffFormResult {
  final String name;
  final String phoneDigits;
  final String vehicle;
  final String pin;
  const _StaffFormResult({
    required this.name,
    required this.phoneDigits,
    required this.vehicle,
    required this.pin,
  });
}

class _StaffFormDialog extends StatefulWidget {
  final StaffModel? existing;
  final String initialPin;
  final String Function() generatePin;
  final List<StaffModel> staffList;
  final List<CustomerModel> customerList;
  const _StaffFormDialog({
    required this.existing,
    required this.initialPin,
    required this.generatePin,
    required this.staffList,
    required this.customerList,
  });

  @override
  State<_StaffFormDialog> createState() => _StaffFormDialogState();
}

class _StaffFormDialogState extends State<_StaffFormDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _vehicleCtrl;
  late final TextEditingController _pinCtrl;
  String? _dialogError;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _phoneCtrl = TextEditingController(text: widget.existing?.phone ?? '');
    _vehicleCtrl = TextEditingController(text: widget.existing?.assignedVehicle ?? '');
    _pinCtrl = TextEditingController(text: widget.initialPin);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _vehicleCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final rawDigits = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    final digits = rawDigits.length > 10 ? rawDigits.substring(rawDigits.length - 10) : rawDigits;
    final pin = _pinCtrl.text.trim();
    if (_nameCtrl.text.trim().isEmpty) {
      setState(() => _dialogError = 'Staff name is required.');
      return;
    }
    if (digits.length != 10) {
      setState(() => _dialogError = 'Enter a valid 10-digit mobile number.');
      return;
    }
    if (pin.length != 4 || int.tryParse(pin) == null) {
      setState(() => _dialogError = 'PIN must be exactly 4 digits.');
      return;
    }
    if (widget.existing == null) {
      final dupError = PhoneValidator.findPlantDuplicate(
        phone: digits,
        staffList: widget.staffList,
        customerList: widget.customerList,
      );
      if (dupError != null) {
        setState(() => _dialogError = dupError);
        return;
      }
    }
    Navigator.pop(
      context,
      _StaffFormResult(
        name: _nameCtrl.text.trim(),
        phoneDigits: digits,
        vehicle: _vehicleCtrl.text.trim(),
        pin: pin,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    return AlertDialog(
      title: Text(existing == null ? 'Add Delivery Staff' : 'Edit Delivery Staff'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Name *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              enabled: existing == null,
              decoration: InputDecoration(
                labelText: '10-digit Mobile *',
                helperText: existing != null ? 'Mobile number is tied to login' : null,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _vehicleCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Vehicle Number'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _pinCtrl,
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
                  onPressed: () => setState(() => _pinCtrl.text = widget.generatePin()),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (_dialogError != null) ...[
              const SizedBox(height: 8),
              Text(_dialogError!, style: const TextStyle(color: AppTheme.dangerRed, fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}
