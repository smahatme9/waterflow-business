import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_helpers.dart';
import '../../data/models/app_user_model.dart';
import '../../data/models/enums.dart';
import '../../data/models/vendor_model.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/saas_service.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  // Staff / Customer tab controllers
  final _memberPhoneCtrl = TextEditingController();
  final _memberPinCtrl = TextEditingController();
  final _plantCodeCtrl = TextEditingController();
  bool _obscurePin = true;

  // Plant Owner (Vendor) tab controllers
  final _businessNameCtrl = TextEditingController();
  final _ownerNameCtrl = TextEditingController();
  final _vendorPhoneCtrl = TextEditingController();
  final _vendorEmailCtrl = TextEditingController();
  final _vendorPassCtrl = TextEditingController();
  bool _obscurePass = true;
  bool _isVendorRegister = false;

  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _tabCtrl.addListener(() {
      if (!_tabCtrl.indexIsChanging && mounted) {
        setState(() => _error = null);
      }
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _memberPhoneCtrl.dispose();
    _memberPinCtrl.dispose();
    _plantCodeCtrl.dispose();
    _businessNameCtrl.dispose();
    _ownerNameCtrl.dispose();
    _vendorPhoneCtrl.dispose();
    _vendorEmailCtrl.dispose();
    _vendorPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _persistAndRoute(AccessCheckResult result, String uid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.prefDemoMode, false);
    await prefs.setString(AppConstants.prefLastRole, result.role.key);
    await prefs.setString(AppConstants.prefVendorId, result.vendorId);
    await prefs.setString(AppConstants.prefLastRefId, result.refId);
    await prefs.setString(AppConstants.prefAuthUid, uid);
    if (result.vendor != null && result.vendor!.plantCode.isNotEmpty) {
      await prefs.setString(AppConstants.prefPlantCode, result.vendor!.plantCode);
      ref.read(activePlantCodeProvider.notifier).state = result.vendor!.plantCode;
    }

    ref.read(demoModeProvider.notifier).state = false;
    ref.read(userRoleProvider.notifier).state = result.role;
    if (result.vendorId.isNotEmpty) {
      ref.read(activeVendorIdProvider.notifier).state = result.vendorId;
    }
    ref.read(activeRefIdProvider.notifier).state = result.refId;
    ref.read(accessStatusProvider.notifier).state = result.statusKey;
    ref.read(accessReasonProvider.notifier).state = result.reason;
    ref.read(isAuthenticatedProvider.notifier).state = true;
    triggerRefresh(ref);

    if (mounted) context.go(result.route);
  }

  Future<void> _submitMemberLogin() async {
    final phone = AuthHelpers.normalize10DigitPhone(_memberPhoneCtrl.text);
    final pin = _memberPinCtrl.text.trim();
    final plantCode = _plantCodeCtrl.text.trim().toUpperCase();

    if (phone.length != 10) {
      setState(() => _error = 'Enter a valid 10-digit mobile number.');
      return;
    }
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      setState(() => _error = 'Enter your 4-digit PIN.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final email = AuthHelpers.internalMemberEmail(phone: phone, plantCode: plantCode);
      final password = AuthHelpers.pinToPassword(pin);
      final cred = await FirebaseAuth.instance
          .signInWithEmailAndPassword(email: email, password: password)
          .timeout(const Duration(seconds: 20));
      final user = cred.user;
      if (user == null) {
        setState(() => _error = 'Sign-in failed. Please try again.');
        return;
      }

      final saas = ref.read(saasServiceProvider);
      final result = await saas.resolveUserAccess(user.uid);
      if (result.outcome == AccessOutcome.accessPaused ||
          result.outcome == AccessOutcome.servicePaused) {
        await _persistAndRoute(result, user.uid);
        return;
      }
      await _persistAndRoute(result, user.uid);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found' || e.code == 'invalid-credential') {
        setState(() => _error = 'Account not found or wrong PIN. Check Mobile, PIN, and Plant Code with your plant owner.');
      } else if (e.code == 'wrong-password') {
        setState(() => _error = 'Incorrect 4-digit PIN. Please try again.');
      } else if (e.code == 'user-disabled') {
        setState(() => _error = 'Your account has been deactivated by the plant owner.');
      } else {
        setState(() => _error = e.message ?? 'Login failed (${e.code}).');
      }
    } catch (e) {
      setState(() => _error = 'Unable to sign in: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitVendorAuth() async {
    final email = _vendorEmailCtrl.text.trim().toLowerCase();
    final pass = _vendorPassCtrl.text;
    final businessName = _businessNameCtrl.text.trim();
    final ownerName = _ownerNameCtrl.text.trim();
    final phone = AuthHelpers.normalize10DigitPhone(_vendorPhoneCtrl.text);

    if (_isVendorRegister) {
      if (businessName.isEmpty) {
        setState(() => _error = 'Enter your Plant / Business Name.');
        return;
      }
      if (ownerName.isEmpty) {
        setState(() => _error = 'Enter the Owner Name.');
        return;
      }
      if (phone.length != 10) {
        setState(() => _error = 'Enter a valid 10-digit mobile number.');
        return;
      }
    }
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    if (pass.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final saas = ref.read(saasServiceProvider);
      final auth = FirebaseAuth.instance;

      if (_isVendorRegister) {
        final cred = await auth
            .createUserWithEmailAndPassword(email: email, password: pass)
            .timeout(const Duration(seconds: 20));
        final user = cred.user;
        if (user == null) {
          setState(() => _error = 'Registration failed. Please try again.');
          return;
        }

        // Anti-abuse: each mobile number can claim the 1-month free trial only ONCE.
        bool alreadyUsed = false;
        try {
          alreadyUsed = await saas.isPhoneUsedForTrial(phone);
        } catch (_) {}

        if (alreadyUsed) {
          try {
            await user.delete();
          } catch (_) {
            await auth.signOut();
          }
          setState(() => _error = 'This mobile number has already claimed a 1-month free trial. Please sign in or contact support.');
          return;
        }

        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final expiresAt = nowMs + Duration(days: AppConstants.trialDays).inMilliseconds;
        final plantCode = AuthHelpers.generatePlantCode(user.uid);
        final vendor = VendorModel(
          id: user.uid,
          businessName: businessName,
          ownerName: ownerName,
          phone: '+91$phone',
          email: email,
          upiId: '',
          address: '',
          state: 'Maharashtra',
          city: '',
          plantCode: plantCode,
          plan: SubscriptionPlan.trial.key,
          isActive: true,
          startedAt: nowMs,
          expiresAt: expiresAt,
          subscriptionStatus: 'active',
          createdAt: nowMs,
        );

        await saas.saveVendor(vendor);
        await saas.saveUserProfile(
          AppUserModel(
            uid: user.uid,
            role: UserRole.vendor,
            vendorId: user.uid,
            refId: '',
            phone: '+91$phone',
            active: true,
          ),
        );
        try {
          await saas.markPhoneUsedForTrial(phone);
        } catch (_) {}

        await _persistAndRoute(
          AccessCheckResult(
            outcome: AccessOutcome.allowed,
            role: UserRole.vendor,
            vendorId: user.uid,
            vendor: vendor,
          ),
          user.uid,
        );
        return;
      }

      // Sign in existing Vendor or Master Admin
      final cred = await auth
          .signInWithEmailAndPassword(email: email, password: pass)
          .timeout(const Duration(seconds: 20));
      final user = cred.user;
      if (user == null) {
        setState(() => _error = 'Sign-in failed. Please try again.');
        return;
      }

      AccessCheckResult result;
      try {
        result = await saas.resolveUserAccess(user.uid);
      } catch (_) {
        // Fallback if network blips right after sign-in: keep vendor scoped to own uid.
        result = AccessCheckResult(
          outcome: AccessOutcome.allowed,
          role: UserRole.vendor,
          vendorId: user.uid,
        );
      }
      await _persistAndRoute(result, user.uid);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'invalid-credential' || e.code == 'wrong-password') {
        setState(() => _error = 'Invalid email or password.');
      } else if (e.code == 'email-already-in-use') {
        setState(() => _error = 'An account with this email already exists. Please sign in.');
      } else {
        setState(() => _error = e.message ?? 'Authentication failed (${e.code}).');
      }
    } catch (e) {
      setState(() => _error = 'Unable to sign in: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            16,
            24,
            MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              const Icon(Icons.water_drop_rounded, size: 52, color: AppTheme.primaryBlue),
              const SizedBox(height: 8),
              Text(
                AppConstants.appName,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                'Sign in to manage water deliveries, jars & billing',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey.shade600),
              ),
              const SizedBox(height: 20),
              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.55),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: TabBar(
                  controller: _tabCtrl,
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  indicator: BoxDecoration(
                    color: AppTheme.primaryBlue,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  labelColor: Colors.white,
                  unselectedLabelColor: Theme.of(context).colorScheme.onSurfaceVariant,
                  tabs: const [
                    Tab(text: 'Staff / Customer'),
                    Tab(text: 'Plant Owner (Vendor)'),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              AnimatedBuilder(
                animation: _tabCtrl,
                builder: (_, __) => _tabCtrl.index == 0
                    ? _buildMemberTab()
                    : _buildVendorTab(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.dangerRed.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.dangerRed.withOpacity(0.35)),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: AppTheme.dangerRed, fontSize: 13),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMemberTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _memberPhoneCtrl,
          keyboardType: TextInputType.phone,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(10),
          ],
          decoration: const InputDecoration(
            labelText: '10-Digit Mobile Number',
            prefixText: '+91 ',
            prefixIcon: Icon(Icons.phone_android),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _memberPinCtrl,
          obscureText: _obscurePin,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          decoration: InputDecoration(
            labelText: '4-Digit PIN',
            prefixIcon: const Icon(Icons.pin_outlined),
            suffixIcon: IconButton(
              icon: Icon(_obscurePin ? Icons.visibility_outlined : Icons.visibility_off_outlined),
              onPressed: () => setState(() => _obscurePin = !_obscurePin),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _plantCodeCtrl,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Plant Code (Optional)',
            hintText: 'e.g. WF101A',
            prefixIcon: Icon(Icons.factory_outlined),
          ),
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _loading ? null : _submitMemberLogin,
          child: _loading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Text('Sign In'),
        ),
        const SizedBox(height: 10),
        Text(
          'Staff and customers are added directly by their water plant owner. Ask your plant owner for your 4-digit PIN and Plant Code.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
      ],
    );
  }

  Widget _buildVendorTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_isVendorRegister) ...[
          TextField(
            controller: _businessNameCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Plant / Business Name *',
              prefixIcon: Icon(Icons.storefront_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ownerNameCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Owner Name *',
              prefixIcon: Icon(Icons.person_outline),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _vendorPhoneCtrl,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(10),
            ],
            decoration: const InputDecoration(
              labelText: '10-Digit Mobile Number *',
              prefixText: '+91 ',
              prefixIcon: Icon(Icons.phone),
            ),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _vendorEmailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Email Address',
            prefixIcon: Icon(Icons.email_outlined),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _vendorPassCtrl,
          obscureText: _obscurePass,
          decoration: InputDecoration(
            labelText: 'Password',
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              icon: Icon(_obscurePass ? Icons.visibility_outlined : Icons.visibility_off_outlined),
              onPressed: () => setState(() => _obscurePass = !_obscurePass),
            ),
          ),
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _loading ? null : _submitVendorAuth,
          child: _loading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(_isVendorRegister ? 'Start 1-Month Free Trial' : 'Sign In'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _loading
              ? null
              : () => setState(() {
                    _isVendorRegister = !_isVendorRegister;
                    _error = null;
                  }),
          child: Text(
            _isVendorRegister
                ? 'Already have a plant account? Sign In'
                : 'New Plant? Start 1-Month Free Trial',
          ),
        ),
      ],
    );
  }
}
