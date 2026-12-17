import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_helpers.dart';
import '../../core/utils/india_locations.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/enums.dart';
import '../../data/repositories/providers.dart';

class CustomerFormScreen extends ConsumerStatefulWidget {
  final String? customerId;
  const CustomerFormScreen({super.key, this.customerId});

  @override
  ConsumerState<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends ConsumerState<CustomerFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final Map<String, TextEditingController> _skuRateCtrls = {};
  String _state = 'Maharashtra';
  String _city = 'Amravati';
  String _groupId = '';
  bool _isActive = true;
  bool _loginEnabled = true;
  bool _saving = false;
  Map<String, List<String>> _locations = {};
  CustomerModel? _existing;

  @override
  void initState() {
    super.initState();
    _pinCtrl.text = AuthHelpers.generatePin();
    _initData();
  }

  TextEditingController _rateCtrlFor(String productId, double? initial) {
    return _skuRateCtrls.putIfAbsent(
      productId,
      () => TextEditingController(
        text: initial != null ? initial.toStringAsFixed(initial % 1 == 0 ? 0 : 2) : '',
      ),
    );
  }

  Future<void> _initData() async {
    final loc = await IndiaLocations.load();
    CustomerModel? existing;
    if (widget.customerId != null) {
      try {
        final list = await ref.read(waterRepositoryProvider).getCustomers();
        existing = list.where((c) => c.id == widget.customerId).firstOrNull;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _locations = loc;
      if (existing != null) {
        _existing = existing;
        _nameCtrl.text = existing.name;
        _phoneCtrl.text = existing.phone;
        _addressCtrl.text = existing.address;
        _pinCtrl.text = existing.pin.isNotEmpty ? existing.pin : AuthHelpers.generatePin();
        _state = loc.containsKey(existing.state) ? existing.state : loc.keys.first;
        final cities = loc[_state] ?? [];
        _city = cities.contains(existing.city) ? existing.city : (cities.isNotEmpty ? cities.first : existing.city);
        _groupId = existing.groupId;
        _isActive = existing.isActive;
        _loginEnabled = existing.loginEnabled;
        for (final entry in existing.customRates.entries) {
          _rateCtrlFor(entry.key, entry.value);
        }
      }
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _pinCtrl.dispose();
    for (final c in _skuRateCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    try {
      final id = _existing?.id ?? 'cust_${DateTime.now().millisecondsSinceEpoch}';
      final rates = Map<String, double>.from(_existing?.customRates ?? {});
      for (final entry in _skuRateCtrls.entries) {
        final parsed = double.tryParse(entry.value.text.trim());
        if (parsed != null && parsed > 0) {
          rates[entry.key] = parsed;
        } else {
          rates.remove(entry.key);
        }
      }

      final pin = _pinCtrl.text.trim().isNotEmpty ? _pinCtrl.text.trim() : AuthHelpers.generatePin();
      var authUid = _existing?.authUid ?? '';

      if (!ref.read(demoModeProvider) && _loginEnabled && authUid.isEmpty && RegExp(r'^\d{4}$').hasMatch(pin)) {
        final vendor = ref.read(vendorProvider).valueOrNull;
        final createdUid = await ref.read(saasServiceProvider).provisionMemberAuth(
              vendorId: ref.read(activeVendorIdProvider),
              plantCode: vendor?.plantCode ?? ref.read(activePlantCodeProvider),
              phone: _phoneCtrl.text.trim(),
              pin: pin,
              role: UserRole.customer,
              refId: id,
            );
        if (createdUid != null) authUid = createdUid;
      } else if (!ref.read(demoModeProvider) && authUid.isNotEmpty) {
        try {
          await ref.read(saasServiceProvider).syncMemberActiveFlag(
                authUid: authUid,
                active: _isActive && _loginEnabled,
              );
        } catch (_) {}
      }

      final model = CustomerModel(
        id: id,
        name: _nameCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        address: _addressCtrl.text.trim(),
        state: _state,
        city: _city,
        groupId: _groupId,
        qrCodeId: _existing?.qrCodeId ?? 'WF-$id',
        dueAmount: _existing?.dueAmount ?? 0,
        isActive: _isActive,
        jarBalances: _existing?.jarBalances ?? {},
        customRates: rates,
        lat: _existing?.lat ?? 20.9374,
        lng: _existing?.lng ?? 77.7796,
        pin: pin,
        loginEnabled: _loginEnabled,
        authUid: authUid,
      );
      await ref
          .read(waterRepositoryProvider)
          .saveCustomer(model)
          .timeout(const Duration(seconds: 12));
      triggerRefresh(ref);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.dangerRed,
            content: Text('Could not save customer: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(groupsProvider).valueOrNull ?? [];
    final products = ref.watch(productsProvider).valueOrNull ?? [];
    final states = _locations.keys.toList()..sort();
    final cities = _locations[_state] ?? const ['Amravati'];

    return Scaffold(
      appBar: AppBar(title: Text(_existing == null ? 'Add Customer' : 'Edit Customer')),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Customer Name *'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Name is required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone Number *'),
                validator: (v) => (v == null || v.replaceAll(RegExp(r'\D'), '').length < 10)
                    ? 'Enter a valid phone number'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _addressCtrl,
                decoration: const InputDecoration(labelText: 'Address *'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Address is required' : null,
              ),
              const SizedBox(height: 12),
              if (states.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: states.contains(_state) ? _state : states.first,
                  decoration: const InputDecoration(labelText: 'State'),
                  items: states
                      .map((s) => DropdownMenuItem(
                            value: s,
                            child: Text(s, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() {
                      _state = v;
                      final nextCities = _locations[v] ?? [];
                      _city = nextCities.isNotEmpty ? nextCities.first : '';
                    });
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: cities.contains(_city) ? _city : cities.first,
                  decoration: const InputDecoration(labelText: 'City'),
                  items: cities
                      .map((c) => DropdownMenuItem(
                            value: c,
                            child: Text(c, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _city = v);
                  },
                ),
                const SizedBox(height: 12),
              ],
              if (groups.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: groups.any((g) => g.id == _groupId) ? _groupId : '',
                  decoration: const InputDecoration(labelText: 'Route / Area Group'),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('Unassigned', overflow: TextOverflow.ellipsis)),
                    ...groups.map((g) => DropdownMenuItem(value: g.id, child: Text(g.name, overflow: TextOverflow.ellipsis))),
                  ],
                  onChanged: (v) => setState(() => _groupId = v ?? ''),
                ),
                const SizedBox(height: 12),
              ],
              Text(
                'Custom Rates per SKU (Optional)',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              ...products.map((p) {
                final ctrl = _rateCtrlFor(p.id, _existing?.customRates[p.id]);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextFormField(
                    controller: ctrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: '${p.name} (Default ₹${p.unitPrice.toStringAsFixed(0)})',
                      hintText: 'Leave empty to use default',
                    ),
                  ),
                );
              }),
              const SizedBox(height: 12),
              Text(
                'Customer App Login PIN',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _pinCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                decoration: InputDecoration(
                  labelText: '4-Digit Login PIN',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Regenerate PIN',
                    onPressed: () => setState(() => _pinCtrl.text = AuthHelpers.generatePin()),
                  ),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Enable App Login'),
                value: _loginEnabled,
                onChanged: (v) => setState(() => _loginEnabled = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active Customer'),
                value: _isActive,
                onChanged: (v) => setState(() => _isActive = v),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.save),
                label: Text(_saving ? 'Saving...' : 'Save Customer'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
