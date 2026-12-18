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
    final nameCtrl = TextEditingController();
    final ownerCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final codeCtrl = TextEditingController(text: 'WF${DateTime.now().millisecondsSinceEpoch % 900 + 100}');
    String selectedPlan = AppConstants.planTrial;
    bool obscurePass = true;
    String? dialogError;
    try {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Add Vendor'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Plant / Business Name *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: ownerCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Owner Name'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phoneCtrl,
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
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Login Email Address *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: passCtrl,
                  obscureText: obscurePass,
                  decoration: InputDecoration(
                    labelText: 'Login Password (min 6 chars) *',
                    suffixIcon: IconButton(
                      icon: Icon(obscurePass ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setLocal(() => obscurePass = !obscurePass),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: codeCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Plant Code'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: selectedPlan,
                  decoration: const InputDecoration(labelText: 'Initial Plan'),
                  items: const [
                    DropdownMenuItem(value: AppConstants.planTrial, child: Text('1 Month Trial (30 days)', overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: AppConstants.plan4M, child: Text('4 Months — ₹999 (120 days)', overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: AppConstants.plan12M, child: Text('12 Months — ₹1,999 (365 days)', overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => selectedPlan = v);
                  },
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
                final digits = phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
                final email = emailCtrl.text.trim();
                final pass = passCtrl.text;
                if (nameCtrl.text.trim().isEmpty) {
                  setLocal(() => dialogError = 'Plant name is required.');
                  return;
                }
                if (digits.length != 10) {
                  setLocal(() => dialogError = 'Enter a valid 10-digit mobile number.');
                  return;
                }
                if (email.isEmpty || !email.contains('@')) {
                  setLocal(() => dialogError = 'Enter a valid email address.');
                  return;
                }
                if (pass.length < 6) {
                  setLocal(() => dialogError = 'Password must be at least 6 characters.');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Create Vendor'),
            ),
          ],
        ),
      ),
    );

    if (ok != true) return;

    final rawDigits = phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    final digits = rawDigits.length > 10 ? rawDigits.substring(rawDigits.length - 10) : rawDigits;
    final formattedPhone = '+91$digits';
    final normalizedPhone = AppFormatters.normalizePhone(digits);
    final email = emailCtrl.text.trim();
    final password = passCtrl.text;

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
      final days = selectedPlan == AppConstants.plan12M
          ? AppConstants.plan12MDays
          : (selectedPlan == AppConstants.plan4M ? AppConstants.plan4MDays : AppConstants.trialDays);

      final vendor = VendorModel(
        id: realUid,
        businessName: nameCtrl.text.trim(),
        ownerName: ownerCtrl.text.trim().isEmpty ? nameCtrl.text.trim() : ownerCtrl.text.trim(),
        phone: formattedPhone,
        email: email,
        plantCode: codeCtrl.text.trim().toUpperCase(),
        upiId: '',
        address: '',
        state: 'Maharashtra',
        city: 'Amravati',
        plan: selectedPlan,
        isActive: true,
        subscriptionStatus: 'active',
        startedAt: now,
        expiresAt: now + Duration(days: days).inMilliseconds,
        createdAt: now,
      );

      final repo = ref.read(waterRepositoryProvider);
      await repo.saveVendorById(vendor);
      await repo.claimTrialPhone(normalizedPhone);
      triggerRefresh(ref);

      if (mounted) {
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
    } finally {
      nameCtrl.dispose();
      ownerCtrl.dispose();
      phoneCtrl.dispose();
      emailCtrl.dispose();
      passCtrl.dispose();
      codeCtrl.dispose();
    }
  }

  Future<void> _showAppConfigDialog(AppConfigModel current) async {
    final upiCtrl = TextEditingController(text: current.upiId);
    final waCtrl = TextEditingController(text: current.supportWhatsApp);
    final verCtrl = TextEditingController(text: '${current.minVersionCode}');
    bool maint = current.maintenanceMode;
    try {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('App Config'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: upiCtrl, decoration: const InputDecoration(labelText: 'Admin UPI ID')),
                const SizedBox(height: 8),
                TextField(controller: waCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Support WhatsApp (91...)')),
                const SizedBox(height: 8),
                TextField(controller: verCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Min Version Code')),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Maintenance Mode'),
                  value: maint,
                  onChanged: (v) => setLocal(() => maint = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(waterRepositoryProvider).saveAppConfig(
            AppConfigModel(
              upiId: upiCtrl.text.trim(),
              supportWhatsApp: waCtrl.text.trim(),
              minVersionCode: int.tryParse(verCtrl.text.trim()) ?? current.minVersionCode,
              maintenanceMode: maint,
            ),
          );
      triggerRefresh(ref);
      if (mounted) {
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
    } finally {
      upiCtrl.dispose();
      waCtrl.dispose();
      verCtrl.dispose();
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
