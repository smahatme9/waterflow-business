import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/app_constants.dart';
import '../../core/services/account_provision_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/app_config_model.dart';
import '../../data/models/vendor_model.dart';
import '../../data/repositories/providers.dart';

class MasterAdminScreen extends ConsumerStatefulWidget {
  const MasterAdminScreen({super.key});

  @override
  ConsumerState<MasterAdminScreen> createState() => _MasterAdminScreenState();
}

class _MasterAdminScreenState extends ConsumerState<MasterAdminScreen> {
  String _search = '';
  String _filter = 'All'; // All | Active | Trial | Expired | Blocked
  bool _busy = false;

  Future<void> _signOut() async {
    await AccountProvisionService.signOutAndClearSession(ref);
    if (mounted) context.go('/auth');
  }

  Future<void> _extendPlan(VendorModel v, String plan, int days) async {
    setState(() => _busy = true);
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final base = v.expiresAt > now ? v.expiresAt : now;
      final updated = v.copyWith(
        plan: plan,
        isActive: true,
        subscriptionStatus: 'active',
        startedAt: v.startedAt > 0 ? v.startedAt : now,
        expiresAt: base + Duration(days: days).inMilliseconds,
      );
      await ref.read(waterRepositoryProvider).saveVendorById(updated);
      triggerRefresh(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${v.businessName}: +$days days (${updated.planLabel}) added.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Failed to update plan: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleBlock(VendorModel v) async {
    setState(() => _busy = true);
    try {
      final updated = v.copyWith(
        isActive: !v.isActive,
        subscriptionStatus: !v.isActive ? 'active' : 'blocked',
      );
      await ref.read(waterRepositoryProvider).saveVendorById(updated);
      triggerRefresh(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${v.businessName} ${updated.isActive ? 'unblocked' : 'blocked'}.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Action failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeVendor(VendorModel v) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Vendor?'),
        content: Text(
          'Permanently delete "${v.businessName}" (${v.plantCode.isNotEmpty ? v.plantCode : v.id}) and all plant data (staff, customers, deliveries, orders, bills, expenses, inventory) plus linked login profiles? Note: Firebase Auth login accounts themselves must be removed manually or via Cloud Function.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() => _busy = true);
    try {
      final normPhone = AppFormatters.normalizePhone(v.phone);
      await ref.read(waterRepositoryProvider).deleteVendor(
            v.id,
            normalizedPhone: normPhone.length >= 10 ? normPhone : null,
          );
      triggerRefresh(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${v.businessName} removed.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Remove failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showAddVendorDialog() async {
    final result = await showDialog<_AddVendorResult>(
      context: context,
      builder: (_) => const _AddVendorDialog(),
    );
    if (result == null || !mounted) return;

    final formattedPhone = '+91${result.phoneDigits}';
    final normalizedPhone = AppFormatters.normalizePhone(result.phoneDigits);
    final email = result.email;
    final password = result.password;

    // Duplicate check against existing vendors before creating Firebase Auth account
    final existingVendors = ref.read(allVendorsProvider).valueOrNull ?? [];
    final duplicateEmail = existingVendors.any((v) => v.email.trim().toLowerCase() == email.toLowerCase());
    final duplicatePhone = existingVendors.any((v) => AppFormatters.normalizePhone(v.phone) == normalizedPhone);
    if (duplicateEmail || duplicatePhone) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.dangerRed,
            content: Text(
              duplicateEmail
                  ? 'A vendor with email "$email" already exists.'
                  : 'A vendor with mobile "$formattedPhone" already exists.',
            ),
          ),
        );
      }
      return;
    }

    setState(() => _busy = true);
    try {
      final isDemo = ref.read(demoModeProvider);
      final realUid = await ref.read(accountProvisionServiceProvider).provisionVendorAccount(
            email: email,
            password: password,
            phone: formattedPhone,
            isDemo: isDemo,
          );

      final now = DateTime.now().millisecondsSinceEpoch;
      final days = result.selectedPlan == AppConstants.plan12M
          ? AppConstants.plan12MDays
          : (result.selectedPlan == AppConstants.plan4M ? AppConstants.plan4MDays : AppConstants.trialDays);

      final vendor = VendorModel(
        id: realUid,
        businessName: result.businessName,
        ownerName: result.ownerName.isEmpty ? result.businessName : result.ownerName,
        phone: formattedPhone,
        email: email,
        plantCode: result.plantCode,
        upiId: '',
        address: '',
        state: 'Maharashtra',
        city: 'Amravati',
        plan: result.selectedPlan,
        isActive: true,
        subscriptionStatus: 'active',
        startedAt: now,
        expiresAt: now + Duration(days: days).inMilliseconds,
        createdAt: now,
      );

      final repo = ref.read(waterRepositoryProvider);
      await repo.saveVendorById(vendor);
      await repo.claimTrialPhone(normalizedPhone);
      if (mounted) {
        triggerRefresh(ref);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Vendor "${vendor.businessName}" created! Login ready with $email.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Failed to add vendor: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showAppConfigDialog(AppConfigModel current) async {
    final updated = await showDialog<AppConfigModel>(
      context: context,
      builder: (_) => _AppConfigDialog(current: current),
    );
    if (updated == null || !mounted) return;
    try {
      await ref.read(waterRepositoryProvider).saveAppConfig(updated);
      if (mounted) {
        triggerRefresh(ref);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('App config saved.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Save failed: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final vendorsAsync = ref.watch(allVendorsProvider);
    final config = ref.watch(appConfigProvider).valueOrNull ?? const AppConfigModel();
    final vendors = vendorsAsync.valueOrNull ?? [];

    final total = vendors.length;
    final activeCount = vendors.where((v) => v.isActive && !v.isExpired).length;
    final trialCount = vendors.where((v) => v.isActive && !v.isExpired && v.plan == AppConstants.planTrial).length;
    final expiringSoonCount = vendors.where((v) => v.isActive && !v.isExpired && v.daysRemaining <= 7).length;
    final expiredOrBlockedCount = vendors.where((v) => !v.isActive || v.isExpired).length;

    final filtered = vendors.where((v) {
      final matchesQuery = _search.isEmpty ||
          v.businessName.toLowerCase().contains(_search) ||
          v.ownerName.toLowerCase().contains(_search) ||
          v.phone.toLowerCase().contains(_search) ||
          v.email.toLowerCase().contains(_search) ||
          v.plantCode.toLowerCase().contains(_search);
      if (!matchesQuery) return false;
      switch (_filter) {
        case 'Active':
          return v.isActive && !v.isExpired;
        case 'Trial':
          return v.isActive && !v.isExpired && v.plan == AppConstants.planTrial;
        case 'Expired':
          return v.isActive && v.isExpired;
        case 'Blocked':
          return !v.isActive;
        default:
          return true;
      }
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Master Admin'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => triggerRefresh(ref),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Sign Out',
            onPressed: _signOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _showAddVendorDialog,
        icon: _busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.add_business),
        label: const Text('Add Vendor'),
      ),
      body: RefreshIndicator(
        onRefresh: () async => triggerRefresh(ref),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
          children: [
            // App Config Card
            Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.tune)),
                title: const Text('App Config', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  'UPI: ${config.upiId.isNotEmpty ? config.upiId : 'Not set'} • WA: ${config.supportWhatsApp.isNotEmpty ? config.supportWhatsApp : 'Not set'}${config.maintenanceMode ? ' • MAINTENANCE' : ''}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: TextButton(
                  onPressed: () => _showAppConfigDialog(config),
                  child: const Text('Edit'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            // KPI Row
            GridView(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                mainAxisExtent: 86,
              ),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _AdminKpi(label: 'Total Vendors', value: '$total', color: AppTheme.primaryBlue),
                _AdminKpi(label: 'Active (Paid + Trial)', value: '$activeCount', color: Colors.green.shade700),
                _AdminKpi(label: 'Trial', value: '$trialCount', color: Colors.orange.shade800),
                _AdminKpi(label: 'Expiring ≤7d', value: '$expiringSoonCount', color: Colors.amber.shade900),
              ],
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                dense: true,
                leading: Icon(Icons.block, color: AppTheme.dangerRed),
                title: const Text('Expired / Blocked Vendors'),
                trailing: Text('$expiredOrBlockedCount', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search plant, owner, phone, email, code...',
                isDense: true,
              ),
              onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['All', 'Active', 'Trial', 'Expired', 'Blocked'].map((f) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(f),
                      selected: _filter == f,
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),
            if (vendorsAsync.isLoading && vendors.isEmpty)
              const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
            else if (filtered.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('No vendors match this filter.')),
                ),
              )
            else
              ...filtered.map((v) {
                final expiryText = v.expiresAt > 0
                    ? AppFormatters.displayDate(DateTime.fromMillisecondsSinceEpoch(v.expiresAt))
                    : 'Not set';
                final badgeColor = !v.isActive
                    ? AppTheme.dangerRed
                    : (v.isExpired
                        ? Colors.deepOrange
                        : (v.plan == AppConstants.planTrial ? Colors.orange.shade800 : Colors.green.shade700));
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                v.businessName.isNotEmpty ? v.businessName : 'Unnamed Plant',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: badgeColor.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                v.statusLabel,
                                style: TextStyle(color: badgeColor, fontWeight: FontWeight.w600, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('Owner: ${v.ownerName} • Code: ${v.plantCode.isNotEmpty ? v.plantCode : '-'}'),
                        Text('Phone: ${v.phone}${v.email.isNotEmpty ? ' • ${v.email}' : ''}'),
                        Text('Plan: ${v.planLabel} • Expires: $expiryText (${v.daysRemaining}d left)'),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            OutlinedButton(
                              onPressed: _busy ? null : () => _extendPlan(v, AppConstants.planTrial, AppConstants.trialDays),
                              child: const Text('+1M Trial'),
                            ),
                            OutlinedButton(
                              onPressed: _busy ? null : () => _extendPlan(v, AppConstants.plan4M, AppConstants.plan4MDays),
                              child: const Text('+4M ₹999'),
                            ),
                            OutlinedButton(
                              onPressed: _busy ? null : () => _extendPlan(v, AppConstants.plan12M, AppConstants.plan12MDays),
                              child: const Text('+12M ₹1,999'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _busy ? null : () => _toggleBlock(v),
                              icon: Icon(v.isActive ? Icons.block : Icons.check_circle, size: 16),
                              label: Text(v.isActive ? 'Block' : 'Unblock'),
                            ),
                            TextButton.icon(
                              onPressed: _busy ? null : () => _removeVendor(v),
                              icon: Icon(Icons.delete_outline, size: 16, color: AppTheme.dangerRed),
                              label: Text('Remove', style: TextStyle(color: AppTheme.dangerRed)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _AdminKpi extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _AdminKpi({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
            ),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
          ],
        ),
      ),
    );
  }
}


class _AddVendorResult {
  final String businessName;
  final String ownerName;
  final String phoneDigits;
  final String email;
  final String password;
  final String plantCode;
  final String selectedPlan;
  const _AddVendorResult({
    required this.businessName,
    required this.ownerName,
    required this.phoneDigits,
    required this.email,
    required this.password,
    required this.plantCode,
    required this.selectedPlan,
  });
}

class _AddVendorDialog extends StatefulWidget {
  const _AddVendorDialog();

  @override
  State<_AddVendorDialog> createState() => _AddVendorDialogState();
}

class _AddVendorDialogState extends State<_AddVendorDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _passCtrl;
  late final TextEditingController _codeCtrl;
  String _selectedPlan = AppConstants.planTrial;
  bool _obscurePass = true;
  String? _dialogError;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController();
    _ownerCtrl = TextEditingController();
    _phoneCtrl = TextEditingController();
    _emailCtrl = TextEditingController();
    _passCtrl = TextEditingController();
    _codeCtrl = TextEditingController(
      text: 'WF${DateTime.now().millisecondsSinceEpoch % 900 + 100}',
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ownerCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final rawDigits = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    final digits = rawDigits.length > 10 ? rawDigits.substring(rawDigits.length - 10) : rawDigits;
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    if (_nameCtrl.text.trim().isEmpty) {
      setState(() => _dialogError = 'Plant name is required.');
      return;
    }
    if (digits.length != 10) {
      setState(() => _dialogError = 'Enter a valid 10-digit mobile number.');
      return;
    }
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _dialogError = 'Enter a valid email address.');
      return;
    }
    if (pass.length < 6) {
      setState(() => _dialogError = 'Password must be at least 6 characters.');
      return;
    }
    Navigator.pop(
      context,
      _AddVendorResult(
        businessName: _nameCtrl.text.trim(),
        ownerName: _ownerCtrl.text.trim(),
        phoneDigits: digits,
        email: email,
        password: pass,
        plantCode: _codeCtrl.text.trim().toUpperCase(),
        selectedPlan: _selectedPlan,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Vendor'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Plant / Business Name *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _ownerCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Owner Name'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              maxLength: 10,
              decoration: const InputDecoration(
                labelText: '10-digit Mobile Number *',
                prefixText: '+91 ',
                counterText: '',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Login Email Address *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _passCtrl,
              obscureText: _obscurePass,
              decoration: InputDecoration(
                labelText: 'Login Password (min 6 chars) *',
                suffixIcon: IconButton(
                  icon: Icon(_obscurePass ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _obscurePass = !_obscurePass),
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _codeCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Plant Code'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              isExpanded: true,
              value: _selectedPlan,
              decoration: const InputDecoration(labelText: 'Initial Plan'),
              items: const [
                DropdownMenuItem(value: AppConstants.planTrial, child: Text('1 Month Trial (30 days)', overflow: TextOverflow.ellipsis)),
                DropdownMenuItem(value: AppConstants.plan4M, child: Text('4 Months — ₹999 (120 days)', overflow: TextOverflow.ellipsis)),
                DropdownMenuItem(value: AppConstants.plan12M, child: Text('12 Months — ₹1,999 (365 days)', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _selectedPlan = v);
              },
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
        FilledButton(onPressed: _submit, child: const Text('Create Vendor')),
      ],
    );
  }
}

class _AppConfigDialog extends StatefulWidget {
  final AppConfigModel current;
  const _AppConfigDialog({required this.current});

  @override
  State<_AppConfigDialog> createState() => _AppConfigDialogState();
}

class _AppConfigDialogState extends State<_AppConfigDialog> {
  late final TextEditingController _upiCtrl;
  late final TextEditingController _waCtrl;
  late final TextEditingController _verCtrl;
  late bool _maint;

  @override
  void initState() {
    super.initState();
    _upiCtrl = TextEditingController(text: widget.current.upiId);
    _waCtrl = TextEditingController(text: widget.current.supportWhatsApp);
    _verCtrl = TextEditingController(text: '${widget.current.minVersionCode}');
    _maint = widget.current.maintenanceMode;
  }

  @override
  void dispose() {
    _upiCtrl.dispose();
    _waCtrl.dispose();
    _verCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('App Config'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _upiCtrl, decoration: const InputDecoration(labelText: 'Admin UPI ID')),
            const SizedBox(height: 8),
            TextField(controller: _waCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Support WhatsApp (91...)')),
            const SizedBox(height: 8),
            TextField(controller: _verCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Min Version Code')),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Maintenance Mode'),
              value: _maint,
              onChanged: (v) => setState(() => _maint = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            Navigator.pop(
              context,
              AppConfigModel(
                upiId: _upiCtrl.text.trim(),
                supportWhatsApp: _waCtrl.text.trim(),
                minVersionCode: int.tryParse(_verCtrl.text.trim()) ?? widget.current.minVersionCode,
                maintenanceMode: _maint,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
