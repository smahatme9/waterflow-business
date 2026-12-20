import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/india_locations.dart';
import '../../core/utils/phone_validator.dart';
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
  final Map<String, TextEditingController> _rateCtrls = {};
  String _state = 'Maharashtra';
  String _city = 'Amravati';
  String _groupId = '';
  bool _isActive = true;
  bool _loginEnabled = true;
  bool _saving = false;
  bool _locating = false;
  double? _lat;
  double? _lng;
  Map<String, List<String>> _locations = {};
  CustomerModel? _existing;

  @override
  void initState() {
    super.initState();
    _pinCtrl.text = _generatePin();
    _initData();
  }

  String _generatePin() {
    final n = 1000 + Random().nextInt(9000);
    return '$n';
  }

  Future<void> _initData() async {
    final loc = await IndiaLocations.load();
    CustomerModel? existing;
    if (widget.customerId != null) {
      try {
        existing = await ref.read(waterRepositoryProvider).getCustomerById(widget.customerId!);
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
        _state = loc.containsKey(existing.state) ? existing.state : loc.keys.first;
        final cities = loc[_state] ?? [];
        _city = cities.contains(existing.city) ? existing.city : (cities.isNotEmpty ? cities.first : existing.city);
        _groupId = existing.groupId;
        _isActive = existing.isActive;
        _loginEnabled = existing.loginEnabled;
        _lat = existing.lat;
        _lng = existing.lng;
        if (existing.pin.isNotEmpty) {
          _pinCtrl.text = existing.pin;
        }
        existing.customRates.forEach((skuId, rate) {
          _rateCtrls[skuId] = TextEditingController(
            text: rate.toStringAsFixed(rate == rate.roundToDouble() ? 0 : 2),
          );
        });
      }
    });
  }

  TextEditingController _ctrlForSku(String skuId) {
    return _rateCtrls.putIfAbsent(skuId, () => TextEditingController());
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _pinCtrl.dispose();
    for (final c in _rateCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _shareLoginOnWhatsApp() async {
    final phone = AppFormatters.normalizePhone(_phoneCtrl.text.trim());
    if (phone.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid 10-digit mobile number first.')),
      );
      return;
    }
    final pin = _pinCtrl.text.trim();
    final msg = Uri.encodeComponent(
      'Hello ${_nameCtrl.text.trim()},\n'
      'Your WaterFlow Business customer login is ready!\n\n'
      'Mobile: ${_phoneCtrl.text.trim()}\n'
      '4-Digit PIN: $pin\n\n'
      'Open WaterFlow Business > Staff / Customer tab > Enter your Mobile Number and 4-Digit PIN to track jars & bills.',
    );
    await launchUrl(Uri.parse('https://wa.me/$phone?text=$msg'), mode: LaunchMode.externalApplication);
  }

  Future<void> _captureCurrentLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: AppTheme.dangerRed,
              content: Text('Location services are off. Please turn on GPS and try again.'),
            ),
          );
        }
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: AppTheme.dangerRed,
              content: Text('Location permission denied.'),
            ),
          );
        }
        return;
      }
      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: AppTheme.dangerRed,
              content: Text('Location permission permanently denied. Enable it in app settings.'),
            ),
          );
        }
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!mounted) return;
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'GPS captured: ${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.dangerRed,
            content: Text('Could not get GPS location: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    try {
      final id = _existing?.id ?? 'cust_${DateTime.now().millisecondsSinceEpoch}';
      final rates = <String, double>{};
      _rateCtrls.forEach((skuId, ctrl) {
        final parsed = double.tryParse(ctrl.text.trim());
        if (parsed != null && parsed > 0) {
          rates[skuId] = parsed;
        }
      });

      final pin = _pinCtrl.text.trim().length == 4 ? _pinCtrl.text.trim() : _generatePin();
      final phoneInput = _existing != null ? _existing!.phone : _phoneCtrl.text;
      final digits = PhoneValidator.last10Digits(phoneInput);
      final effectiveActive = _isActive && _loginEnabled;

      // Plant-wide duplicate mobile check across BOTH staff and customers (BUG-08)
      if (_existing == null && digits.length == 10) {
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

      String authUid = _existing?.authUid ?? '';
      if (digits.length == 10) {
        final vendorId = ref.read(activeVendorIdProvider);
        final isDemo = ref.read(demoModeProvider);
        if (_loginEnabled || authUid.isEmpty) {
          authUid = await ref.read(accountProvisionServiceProvider).provisionStaffOrCustomer(
                role: UserRole.customer,
                vendorId: vendorId,
                refId: id,
                phone: digits,
                pin: pin,
                previousPin: _existing?.pin ?? '',
                active: effectiveActive,
                isDemo: isDemo,
              );
        } else if (authUid.isNotEmpty) {
          await ref.read(waterRepositoryProvider).setUserActive(authUid, false);
        }
      }

      final model = CustomerModel(
        id: id,
        name: _nameCtrl.text.trim(),
        phone: digits.length == 10 ? digits : phoneInput.trim(),
        address: _addressCtrl.text.trim(),
        state: _state,
        city: _city,
        groupId: _groupId,
        qrCodeId: _existing?.qrCodeId ?? 'WF-$id',
        dueAmount: _existing?.dueAmount ?? 0,
        isActive: _isActive,
        jarBalances: _existing?.jarBalances ?? {},
        customRates: rates,
        lat: _lat,
        lng: _lng,
        pin: pin,
        loginEnabled: _loginEnabled,
        authUid: authUid,
      );
      final repo = ref.read(waterRepositoryProvider);
      if (_existing == null) {
        await repo.saveCustomer(model).timeout(const Duration(seconds: 12));
      } else {
        // Edit: update only profile fields so a delivery recorded meanwhile
        // (due / jar balance) is never overwritten by this stale form.
        await repo.updateCustomerProfile(model).timeout(const Duration(seconds: 12));
      }
      triggerRefresh(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _existing == null
                  ? 'Customer "${model.name}" added! Login PIN: $pin'
                  : 'Customer "${model.name}" updated.',
            ),
          ),
        );
        context.pop();
      }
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
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  enabled: _existing == null,
                  decoration: InputDecoration(
                    labelText: 'Phone Number *',
                    helperText: _existing != null ? 'Mobile number is tied to login' : null,
                  ),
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
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _locating ? null : _captureCurrentLocation,
                        icon: _locating
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.my_location),
                        label: Text(
                          _locating ? 'Getting GPS...' : 'Use Current GPS Location',
                        ),
                      ),
                    ),
                    if (_lat != null && _lng != null) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Clear GPS Location',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() {
                          _lat = null;
                          _lng = null;
                        }),
                      ),
                    ],
                  ],
                ),
                if (_lat != null && _lng != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Saved GPS: ${_lat!.toStringAsFixed(5)}, ${_lng!.toStringAsFixed(5)}',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                    ),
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
                const SizedBox(height: 6),
                Text('Custom Rates per SKU (Optional)', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('Leave blank to use default plant price.', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                const SizedBox(height: 8),
                if (products.isEmpty)
                  TextFormField(
                    controller: _ctrlForSku('jar_20l'),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: '20L Normal Jar Rate (₹)',
                      hintText: 'Default ₹30',
                    ),
                  )
                else
                  ...products.map((p) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TextFormField(
                          controller: _ctrlForSku(p.id),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                            labelText: '${p.name} Custom Rate (₹)',
                            hintText: 'Default ₹${p.unitPrice.toStringAsFixed(0)}',
                          ),
                        ),
                      )),
                const SizedBox(height: 10),
                Text('App Login PIN', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _pinCtrl,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        decoration: const InputDecoration(
                          labelText: '4-Digit Login PIN',
                          counterText: '',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Regenerate PIN',
                      onPressed: () => setState(() => _pinCtrl.text = _generatePin()),
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: _shareLoginOnWhatsApp,
                  icon: const Icon(Icons.chat),
                  label: const Text('Share Login on WhatsApp'),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Login Enabled'),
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
      ),
    );
  }
}
