import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_helpers.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/app_config_model.dart';
import '../../data/models/enums.dart';
import '../../data/models/vendor_model.dart';
import '../../data/repositories/providers.dart';

class AdminScreen extends ConsumerStatefulWidget {
  const AdminScreen({super.key});

  @override
  ConsumerState<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends ConsumerState<AdminScreen> {
  final _searchCtrl = TextEditingController();
  String _filter = 'all'; // all | active | trial | expired | blocked
  bool _loading = false;
  List<VendorModel> _vendors = [];
  AppConfigModel _config = const AppConfigModel();
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    if (ref.read(demoModeProvider)) {
      final now = DateTime.now().millisecondsSinceEpoch;
      setState(() {
        _vendors = [
          VendorModel(
            id: 'demo_v1',
            businessName: 'AquaPure Water Supply',
            ownerName: 'Rajesh Sharma',
            phone: '+919876543210',
            email: 'rajesh@aquapure.in',
            upiId: 'aquapure@upi',
            address: 'MIDC Road',
            state: 'Maharashtra',
            city: 'Amravati',
            plantCode: 'WF101A',
            plan: 'plan_12m',
            isActive: true,
            startedAt: now - 86400000 * 30,
            expiresAt: now + 86400000 * 335,
            createdAt: now - 86400000 * 30,
          ),
        ];
        _config = const AppConfigModel(upiId: 'waterflow@upi', supportWhatsApp: '919999999999');
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final saas = ref.read(saasServiceProvider);
      final vendors = await saas.listAllVendors();
      final cfg = await saas.fetchAppConfig();
      if (!mounted) return;
      setState(() {
        _vendors = vendors;
        _config = cfg;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Failed to load admin data: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _extendPlan(VendorModel vendor, SubscriptionPlan plan) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final base = vendor.expiresAt > nowMs ? vendor.expiresAt : nowMs;
    final newExpiry = base + Duration(days: plan.durationDays).inMilliseconds;
    final updated = vendor.copyWith(
      plan: plan.key,
      isActive: true,
      startedAt: vendor.startedAt > 0 ? vendor.startedAt : nowMs,
      expiresAt: newExpiry,
      subscriptionStatus: 'active',
    );
    await _saveVendorUpdate(updated, 'Extended ${vendor.businessName} (+${plan.durationDays}d)');
  }

  Future<void> _toggleBlock(VendorModel vendor) async {
    final nextActive = !vendor.isActive;
    final updated = vendor.copyWith(
      isActive: nextActive,
      subscriptionStatus: nextActive ? 'active' : 'blocked',
    );
    await _saveVendorUpdate(
      updated,
      '${nextActive ? 'Unblocked' : 'Blocked'} ${vendor.businessName}',
    );
  }

  Future<void> _saveVendorUpdate(VendorModel updated, String successMsg) async {
    try {
      if (!ref.read(demoModeProvider)) {
        await ref.read(saasServiceProvider).saveVendor(updated);
      }
      setState(() {
        final idx = _vendors.indexWhere((v) => v.id == updated.id);
        if (idx >= 0) _vendors[idx] = updated;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(successMsg)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Update failed: $e')),
        );
      }
    }
  }

  Future<void> _removeVendor(VendorModel vendor) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Vendor?'),
        content: Text('Delete "${vendor.businessName}" and all its plant data? This cannot be undone.'),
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
    if (ok != true) return;
    try {
      if (!ref.read(demoModeProvider)) {
        await ref.read(saasServiceProvider).deleteVendorTree(vendor.id);
      }
      setState(() => _vendors.removeWhere((v) => v.id == vendor.id));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Removed ${vendor.businessName}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Delete failed: $e')),
        );
      }
    }
  }

  Future<void> _addVendorDialog() async {
    final bizCtrl = TextEditingController();
    final ownerCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    var selectedPlan = SubscriptionPlan.trial;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Vendor'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: bizCtrl, decoration: const InputDecoration(labelText: 'Plant Name *')),
                const SizedBox(height: 8),
                TextField(controller: ownerCtrl, decoration: const InputDecoration(labelText: 'Owner Name *')),
                const SizedBox(height: 8),
                TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: '10-Digit Mobile *')),
                const SizedBox(height: 8),
                TextField(controller: emailCtrl, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email')),
                const SizedBox(height: 12),
                DropdownButtonFormField<SubscriptionPlan>(
                  isExpanded: true,
                  value: selectedPlan,
                  decoration: const InputDecoration(labelText: 'Starting Plan'),
                  items: SubscriptionPlan.values
                      .map((p) => DropdownMenuItem(
                            value: p,
                            child: Text('${p.label} (₹${p.priceInr})', overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setS(() => selectedPlan = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
          ],
        ),
      ),
    );

    if (ok != true || bizCtrl.text.trim().isEmpty) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final id = 'vendor_$nowMs';
    final phone = AuthHelpers.normalize10DigitPhone(phoneCtrl.text);
    final v = VendorModel(
      id: id,
      businessName: bizCtrl.text.trim(),
      ownerName: ownerCtrl.text.trim(),
      phone: phone.isNotEmpty ? '+91$phone' : phoneCtrl.text.trim(),
      email: emailCtrl.text.trim(),
      upiId: '',
      address: '',
      state: 'Maharashtra',
      city: '',
      plantCode: AuthHelpers.generatePlantCode(id),
      plan: selectedPlan.key,
      isActive: true,
      startedAt: nowMs,
      expiresAt: nowMs + Duration(days: selectedPlan.durationDays).inMilliseconds,
      createdAt: nowMs,
    );
    await _saveVendorUpdate(v, 'Added ${v.businessName} (Code: ${v.plantCode})');
    setState(() {
      if (!_vendors.any((x) => x.id == v.id)) _vendors.insert(0, v);
    });
  }

  Future<void> _editAppConfigDialog() async {
    final upiCtrl = TextEditingController(text: _config.upiId);
    final waCtrl = TextEditingController(text: _config.supportWhatsApp);
    final verCtrl = TextEditingController(text: _config.minVersionCode.toString());
    var maintenance = _config.maintenanceMode;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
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
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Maintenance Mode'),
                  value: maintenance,
                  onChanged: (v) => setS(() => maintenance = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save Config')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final nextCfg = AppConfigModel(
      upiId: upiCtrl.text.trim(),
      supportWhatsApp: waCtrl.text.trim(),
      minVersionCode: int.tryParse(verCtrl.text.trim()) ?? 1,
      maintenanceMode: maintenance,
    );
    try {
      if (!ref.read(demoModeProvider)) {
        await ref.read(saasServiceProvider).saveAppConfig(nextCfg);
      }
      setState(() => _config = nextCfg);
      triggerRefresh(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('App Config saved.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Save failed: $e')),
        );
      }
    }
  }

  Future<void> _signOut() async {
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
    if (mounted) context.go('/auth');
  }

  @override
  Widget build(BuildContext context) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final total = _vendors.length;
    final activeCount = _vendors.where((v) => v.isSubscriptionActiveAt(nowMs)).length;
    final trialCount = _vendors.where((v) => v.isSubscriptionActiveAt(nowMs) && v.plan == 'trial').length;
    final expiringSoonCount = _vendors.where((v) => v.isExpiringSoonAt(nowMs)).length;
    final expiredOrBlocked = _vendors.where((v) => !v.isSubscriptionActiveAt(nowMs)).length;

    final query = _searchCtrl.text.trim().toLowerCase();
    final filtered = _vendors.where((v) {
      final matchFilter = switch (_filter) {
        'active' => v.isSubscriptionActiveAt(nowMs),
        'trial' => v.isSubscriptionActiveAt(nowMs) && v.plan == 'trial',
        'expired' => v.isActive && v.isExpiredAt(nowMs),
        'blocked' => !v.isActive,
        _ => true,
      };
      if (!matchFilter) return false;
      if (query.isEmpty) return true;
      return v.businessName.toLowerCase().contains(query) ||
          v.ownerName.toLowerCase().contains(query) ||
          v.phone.toLowerCase().contains(query) ||
          v.email.toLowerCase().contains(query) ||
          v.plantCode.toLowerCase().contains(query);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Master Admin Panel'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
          IconButton(icon: const Icon(Icons.logout), onPressed: _signOut),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addVendorDialog,
        icon: const Icon(Icons.add_business),
        label: const Text('Add Vendor'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
        children: [
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            mainAxisExtent: 74,
            children: [
              _kpi('Total Vendors', '$total', AppTheme.primaryBlue),
              _kpi('Active', '$activeCount', Colors.green),
              _kpi('Trial', '$trialCount', Colors.orange),
              _kpi('Expiring <=7d', '$expiringSoonCount', Colors.deepOrange),
              _kpi('Expired/Blocked', '$expiredOrBlocked', AppTheme.dangerRed),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.settings_applications_outlined),
              title: const Text('App Config'),
              subtitle: Text(
                'UPI: ${_config.upiId.isNotEmpty ? _config.upiId : 'Not set'} • WA: ${_config.supportWhatsApp.isNotEmpty ? _config.supportWhatsApp : 'Not set'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: TextButton(onPressed: _editAppConfigDialog, child: const Text('Edit')),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchCtrl,
            decoration: const InputDecoration(
              hintText: 'Search plant, owner, mobile, code...',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['all', 'active', 'trial', 'expired', 'blocked'].map((key) {
                final label = key[0].toUpperCase() + key.substring(1);
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(label),
                    selected: _filter == key,
                    onSelected: (_) => setState(() => _filter = key),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_error!, style: const TextStyle(color: AppTheme.dangerRed)),
            ),
          ...filtered.map((v) => _vendorCard(v, nowMs)),
          if (!_loading && filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('No vendors match this filter.')),
            ),
        ],
      ),
    );
  }

  Widget _kpi(String label, String value, Color color) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color),
              ),
            ),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _vendorCard(VendorModel v, int nowMs) {
    final status = v.statusLabelAt(nowMs);
    final statusColor = switch (status) {
      'Active' => Colors.green,
      'Trial' => Colors.orange,
      'Expired' => AppTheme.dangerRed,
      _ => Colors.grey.shade700,
    };
    final expiryText = v.expiresAt > 0
        ? AppFormatters.displayDate(DateTime.fromMillisecondsSinceEpoch(v.expiresAt))
        : 'Unlimited';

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
                    v.businessName.isNotEmpty ? v.businessName : v.id,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(status, style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('Owner: ${v.ownerName} • Ph: ${v.phone}', style: const TextStyle(fontSize: 13)),
            if (v.email.isNotEmpty) Text('Email: ${v.email}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
            Text('Code: ${v.plantCode.isNotEmpty ? v.plantCode : '-'} • Plan: ${v.plan} • Expiry: $expiryText', style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ActionChip(label: const Text('+1M Trial'), onPressed: () => _extendPlan(v, SubscriptionPlan.trial)),
                ActionChip(label: const Text('+4M (₹999)'), onPressed: () => _extendPlan(v, SubscriptionPlan.plan4m)),
                ActionChip(label: const Text('+12M (₹1,999)'), onPressed: () => _extendPlan(v, SubscriptionPlan.plan12m)),
                ActionChip(
                  label: Text(v.isActive ? 'Block' : 'Unblock'),
                  onPressed: () => _toggleBlock(v),
                ),
                ActionChip(
                  label: const Text('Remove', style: TextStyle(color: AppTheme.dangerRed)),
                  onPressed: () => _removeVendor(v),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
