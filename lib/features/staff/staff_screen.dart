import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_helpers.dart';
import '../../data/models/enums.dart';
import '../../data/models/staff_model.dart';
import '../../data/repositories/providers.dart';

class StaffScreen extends ConsumerWidget {
  const StaffScreen({super.key});

  Future<void> _addStaffDialog(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final vehicleCtrl = TextEditingController();
    final pinCtrl = TextEditingController(text: AuthHelpers.generatePin());
    String? errorMsg;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Delivery Staff'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Name *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  decoration: const InputDecoration(labelText: '10-Digit Mobile *', prefixText: '+91 '),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: vehicleCtrl,
                  decoration: const InputDecoration(labelText: 'Vehicle Number'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: pinCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  decoration: InputDecoration(
                    labelText: '4-Digit Login PIN',
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.refresh),
                      onPressed: () => setS(() => pinCtrl.text = AuthHelpers.generatePin()),
                    ),
                  ),
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(errorMsg!, style: const TextStyle(color: AppTheme.dangerRed, fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) {
                  setS(() => errorMsg = 'Name is required.');
                  return;
                }
                if (AuthHelpers.normalize10DigitPhone(phoneCtrl.text).length != 10) {
                  setS(() => errorMsg = 'Enter a valid 10-digit mobile number.');
                  return;
                }
                if (!RegExp(r'^\d{4}$').hasMatch(pinCtrl.text.trim())) {
                  setS(() => errorMsg = 'PIN must be 4 digits.');
                  return;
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

    try {
      final id = 'staff_${DateTime.now().millisecondsSinceEpoch}';
      final phone = AuthHelpers.normalize10DigitPhone(phoneCtrl.text);
      final pin = pinCtrl.text.trim();
      String authUid = '';

      if (!ref.read(demoModeProvider)) {
        final vendor = ref.read(vendorProvider).valueOrNull;
        final createdUid = await ref.read(saasServiceProvider).provisionMemberAuth(
              vendorId: ref.read(activeVendorIdProvider),
              plantCode: vendor?.plantCode ?? ref.read(activePlantCodeProvider),
              phone: phone,
              pin: pin,
              role: UserRole.staff,
              refId: id,
            );
        if (createdUid != null) authUid = createdUid;
      }

      await ref
          .read(waterRepositoryProvider)
          .saveStaff(
            StaffModel(
              id: id,
              name: nameCtrl.text.trim(),
              phone: '+91$phone',
              assignedVehicle: vehicleCtrl.text.trim(),
              isActive: true,
              pin: pin,
              loginEnabled: true,
              authUid: authUid,
            ),
          )
          .timeout(const Duration(seconds: 12));
      triggerRefresh(ref);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not save staff: $e')),
        );
      }
    }
  }

  Future<void> _shareLoginOnWhatsApp(BuildContext context, WidgetRef ref, StaffModel s) async {
    final vendor = ref.read(vendorProvider).valueOrNull;
    final msg = AuthHelpers.buildMemberLoginMessage(
      businessName: vendor?.businessName ?? 'WaterFlow Business',
      memberName: s.name,
      roleLabel: 'Delivery Staff',
      plantCode: vendor?.plantCode ?? ref.read(activePlantCodeProvider),
      phone: s.phone,
      pin: s.pin.isNotEmpty ? s.pin : 'Ask Owner',
    );
    final url = AuthHelpers.buildWhatsAppShareUrl(phone: s.phone, message: msg);
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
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
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(12),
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
                            Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                            Text('${s.phone}${s.assignedVehicle.isNotEmpty ? ' • ${s.assignedVehicle}' : ''}', style: const TextStyle(fontSize: 12)),
                            Text('PIN: ${s.pin.isNotEmpty ? s.pin : 'Not set'} • $count trips', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                          ],
                        ),
                      ),
                      Switch(
                        value: s.isActive,
                        onChanged: (val) async {
                          try {
                            final updated = s.copyWith(isActive: val, loginEnabled: val);
                            await ref
                                .read(waterRepositoryProvider)
                                .saveStaff(updated)
                                .timeout(const Duration(seconds: 12));
                            if (!ref.read(demoModeProvider) && s.authUid.isNotEmpty) {
                              await ref.read(saasServiceProvider).syncMemberActiveFlag(
                                    authUid: s.authUid,
                                    active: val,
                                  );
                            }
                            triggerRefresh(ref);
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Update failed: $e')),
                              );
                            }
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: () => _shareLoginOnWhatsApp(context, ref, s),
                        icon: const Icon(Icons.chat, size: 18, color: Colors.green),
                        label: const Text('Share Login on WhatsApp'),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20, color: AppTheme.dangerRed),
                        onPressed: () async {
                          try {
                            await ref
                                .read(waterRepositoryProvider)
                                .deleteStaff(s.id)
                                .timeout(const Duration(seconds: 12));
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
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
