import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/utils/india_locations.dart';
import '../../data/models/customer_model.dart';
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
  final _jarRateCtrl = TextEditingController();
  String _state = 'Maharashtra';
  String _city = 'Amravati';
  String _groupId = '';
  bool _isActive = true;
  Map<String, List<String>> _locations = {};
  CustomerModel? _existing;

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    final loc = await IndiaLocations.load();
    CustomerModel? existing;
    if (widget.customerId != null) {
      final list = await ref.read(waterRepositoryProvider).getCustomers();
      existing = list.where((c) => c.id == widget.customerId).firstOrNull;
    }
    if (!mounted) return;
    setState(() {
      _locations = loc;
      if (existing != null) {
        _existing = existing;
        _nameCtrl.text = existing.name;
        _phoneCtrl.text = existing.phone;
        _addressCtrl.text = existing.address;
        _state = loc.containsKey(existing.state) ? existing.state : loc.keys.first;
        final cities = loc[_state] ?? [];
        _city = cities.contains(existing.city) ? existing.city : (cities.isNotEmpty ? cities.first : existing.city);
        _groupId = existing.groupId;
        _isActive = existing.isActive;
        if (existing.customRates['jar_20l'] != null) {
          _jarRateCtrl.text = existing.customRates['jar_20l']!.toStringAsFixed(0);
        }
      }
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _jarRateCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final id = _existing?.id ?? 'cust_${DateTime.now().millisecondsSinceEpoch}';
    final rates = Map<String, double>.from(_existing?.customRates ?? {});
    final parsedRate = double.tryParse(_jarRateCtrl.text.trim());
    if (parsedRate != null && parsedRate > 0) {
      rates['jar_20l'] = parsedRate;
    } else {
      rates.remove('jar_20l');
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
    );
    await ref.read(waterRepositoryProvider).saveCustomer(model);
    triggerRefresh(ref);
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(groupsProvider).valueOrNull ?? [];
    final states = _locations.keys.toList()..sort();
    final cities = _locations[_state] ?? const ['Amravati'];

    return Scaffold(
      appBar: AppBar(title: Text(_existing == null ? 'Add Customer' : 'Edit Customer')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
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
              validator: (v) => (v == null || v.trim().length < 10) ? 'Enter a valid phone number' : null,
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
                value: states.contains(_state) ? _state : states.first,
                decoration: const InputDecoration(labelText: 'State'),
                items: states.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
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
                value: cities.contains(_city) ? _city : cities.first,
                decoration: const InputDecoration(labelText: 'City'),
                items: cities.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _city = v);
                },
              ),
              const SizedBox(height: 12),
            ],
            if (groups.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                value: groups.any((g) => g.id == _groupId) ? _groupId : '',
                decoration: const InputDecoration(labelText: 'Route / Area Group'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Unassigned')),
                  ...groups.map((g) => DropdownMenuItem(value: g.id, child: Text(g.name))),
                ],
                onChanged: (v) => setState(() => _groupId = v ?? ''),
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _jarRateCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Custom 20L Jar Rate (Optional, ₹)',
                hintText: 'Leave empty to use default SKU price',
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active Customer'),
              value: _isActive,
              onChanged: (v) => setState(() => _isActive = v),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save),
              label: const Text('Save Customer'),
            ),
          ],
        ),
      ),
    );
  }
}
