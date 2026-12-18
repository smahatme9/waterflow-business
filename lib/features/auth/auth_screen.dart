import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/enums.dart';
import '../../data/models/user_profile_model.dart';
import '../../data/models/vendor_model.dart';
import '../../data/repositories/providers.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  // Tab 1: Staff / Customer (default — 10-digit Mobile + 4-Digit PIN only)
  final _scPhoneCtrl = TextEditingController();
  final _scPinCtrl = TextEditingController();
  bool _obscurePin = true;

  // Tab 2: Plant Owner (Vendor)
  final _plantNameCtrl = TextEditingController();
  final _ownerNameCtrl = TextEditingController();
  final _vendorPhoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _isVendorRegister = false;
  bool _obscurePass = true;

  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _scPhoneCtrl.dispose();
    _scPinCtrl.dispose();
    _plantNameCtrl.dispose();
    _ownerNameCtrl.dispose();
    _vendorPhoneCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _cacheSession({
    required UserRole role,
    required String vendorId,
    required String refId,
    required String plantCode,
    required bool subActive,
    required int subExpiresAt,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.prefDemoMode, false);
    await prefs.setString(AppConstants.prefLastRole, role.key);
    await prefs.setString(AppConstants.prefVendorId, vendorId);
    await prefs.setString(AppConstants.prefRefId, refId);
    await prefs.setString(AppConstants.prefPlantCode, plantCode);
    await prefs.setBool(AppConstants.prefSubActive, subActive);
    await prefs.setInt(AppConstants.prefSubExpiresAt, subExpiresAt);

    ref.read(demoModeProvider.notifier).state = false;
    ref.read(userRoleProvider.notifier).state = role;
    ref.read(activeVendorIdProvider.notifier).state = vendorId;
    ref.read(currentRefIdProvider.notifier).state = refId;
    ref.read(plantCodeProvider.notifier).state = plantCode;
    ref.read(subscriptionActiveProvider.notifier).state = subActive;
    ref.read(subscriptionExpiresAtProvider.notifier).state = subExpiresAt;
    ref.read(isAuthenticatedProvider.notifier).state = true;
    triggerRefresh(ref);
  }

  Future<void> _submitStaffCustomer() async {
    final rawDigits = _scPhoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    final digits = rawDigits.length > 10 ? rawDigits.substring(rawDigits.length - 10) : rawDigits;
    final pin = _scPinCtrl.text.trim();

    if (digits.length != 10) {
      setState(() => _error = 'Enter a valid 10-digit mobile number.');
      return;
    }
    if (pin.length != 4 || int.tryParse(pin) == null) {
      setState(() => _error = 'Enter your 4-digit PIN.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final email = AppConstants.staffCustomerEmail(phone: digits);
      final password = AppConstants.pinToFirebasePassword(pin);
      final cred = await FirebaseAuth.instance
          .signInWithEmailAndPassword(email: email, password: password)
          .timeout(const Duration(seconds: 20));
      final user = cred.user;
      if (user == null) {
        setState(() => _error = 'Login failed. Please try again.');
        return;
      }

      final repo = ref.read(waterRepositoryProvider);
      final profile = await repo.getUserProfile(user.uid);
      if (profile == null || profile.vendorId.isEmpty) {
        await FirebaseAuth.instance.signOut();
        setState(() => _error = 'Account not added by any active water plant.');
        return;
      }
      if (!profile.active) {
        await FirebaseAuth.instance.signOut();
        setState(() => _error = 'Your access has been deactivated by the plant owner.');
        return;
      }

      // Check vendor existence and subscription status (BUG-05)
      ref.read(activeVendorIdProvider.notifier).state = profile.vendorId;
      final vendor = await ref.read(waterRepositoryProvider).getVendorOrNull();
      if (vendor == null) {
        await FirebaseAuth.instance.signOut();
        setState(() => _error = 'Account removed or inactive.');
        return;
      }
      final subValid = vendor.isSubscriptionValid;

      await _cacheSession(
        role: profile.role,
        vendorId: profile.vendorId,
        refId: profile.refId,
        plantCode: vendor.plantCode,
        subActive: subValid,
        subExpiresAt: vendor.expiresAt,
      );

      if (mounted) {
        context.go(subValid ? '/dashboard' : '/subscription-locked');
      }
    } on FirebaseAuthException catch (e) {
      String msg = 'Wrong PIN or account not added by your plant owner.';
      if (e.code == 'network-request-failed') {
        msg = 'No internet connection. Please try again.';
      }
      setState(() => _error = msg);
    } catch (e) {
      setState(() => _error = 'Unable to sign in: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitVendor() async {
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    final rawPhone = _vendorPhoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    final phoneDigits = rawPhone.length > 10 ? rawPhone.substring(rawPhone.length - 10) : rawPhone;
    final plantName = _plantNameCtrl.text.trim();
    final ownerName = _ownerNameCtrl.text.trim();

    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    if (pass.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters.');
      return;
    }
    if (_isVendorRegister) {
      if (plantName.isEmpty) {
        setState(() => _error = 'Enter your plant or business name.');
        return;
      }
      if (phoneDigits.length != 10) {
        setState(() => _error = 'Enter a valid 10-digit mobile number.');
        return;
      }
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final auth = FirebaseAuth.instance;
      final UserCredential cred;
      if (_isVendorRegister) {
        cred = await auth
            .createUserWithEmailAndPassword(email: email, password: pass)
            .timeout(const Duration(seconds: 20));
      } else {
        cred = await auth
            .signInWithEmailAndPassword(email: email, password: pass)
            .timeout(const Duration(seconds: 20));
      }

      final user = cred.user;
      if (user == null) {
        setState(() => _error = 'Sign-in failed. Please try again.');
        return;
      }

      final repo = ref.read(waterRepositoryProvider);

      // 1. Check Master Admin node first (`admins/{uid}: true`)
      if (!_isVendorRegister) {
        final admin = await repo.isAdmin(user.uid);
        if (admin) {
          await _cacheSession(
            role: UserRole.admin,
            vendorId: user.uid,
            refId: '',
            plantCode: '',
            subActive: true,
            subExpiresAt: 0,
          );
          if (mounted) context.go('/admin');
          return;
        }
      }

      // 2. Trial anti-abuse check on signup with rollback on failure (BUG-13)
      if (_isVendorRegister) {
        final normalized = AppFormatters.normalizePhone(phoneDigits);
        bool trialPhoneClaimed = false;
        try {
          final used = await repo.isPhoneUsedForTrial(normalized);
          if (used) {
            await user.delete().catchError((_) {});
            await auth.signOut().catchError((_) {});
            setState(() => _error = 'This mobile number has already claimed the 1-month free trial.');
            return;
          }

          final now = DateTime.now().millisecondsSinceEpoch;
          final expiresAt = now + const Duration(days: AppConstants.trialDays).inMilliseconds;
          final code = 'WF${now % 900 + 100}';
          final vendor = VendorModel(
            id: user.uid,
            businessName: plantName,
            ownerName: ownerName.isNotEmpty ? ownerName : plantName,
            phone: '+91$phoneDigits',
            email: email,
            plantCode: code,
            upiId: '',
            address: '',
            state: 'Maharashtra',
            city: '',
            plan: AppConstants.planTrial,
            isActive: true,
            subscriptionStatus: 'active',
            startedAt: now,
            expiresAt: expiresAt,
            createdAt: now,
          );

          ref.read(activeVendorIdProvider.notifier).state = user.uid;
          await ref.read(waterRepositoryProvider).saveVendor(vendor);
          await ref.read(waterRepositoryProvider).saveUserProfile(
                UserProfileModel(
                  uid: user.uid,
                  role: UserRole.vendor,
                  vendorId: user.uid,
                  phone: '+91$phoneDigits',
                  active: true,
                ),
              );
          // Claim trial phone only after vendor & user profile writes succeed.
          await repo.claimTrialPhone(normalized);
          trialPhoneClaimed = true;

          await _cacheSession(
            role: UserRole.vendor,
            vendorId: user.uid,
            refId: '',
            plantCode: code,
            subActive: true,
            subExpiresAt: expiresAt,
          );
          if (mounted) context.go('/dashboard');
          return;
        } catch (e) {
          if (trialPhoneClaimed) {
            await repo.releaseTrialPhone(normalized).catchError((_) {});
          }
          await user.delete().catchError((_) {});
          await auth.signOut().catchError((_) {});
          setState(() => _error = 'Account setup failed due to a connection error. Please try signing up again.');
          return;
        }
      }

      // 3. Existing vendor sign-in: check `users/{uid}` and `vendors/{vendorId}` (BUG-05)
      final profile = await repo.getUserProfile(user.uid);
      if (profile == null) {
        await auth.signOut();
        setState(() => _error = 'Account removed or inactive.');
        return;
      }
      if (!profile.active) {
        await auth.signOut();
        setState(() => _error = 'Your account has been deactivated. Contact support.');
        return;
      }
      final targetVendorId = profile.vendorId.isNotEmpty ? profile.vendorId : user.uid;
      final role = profile.role;
      ref.read(activeVendorIdProvider.notifier).state = targetVendorId;
      final vendor = await ref.read(waterRepositoryProvider).getVendorOrNull();
      if (vendor == null) {
        await auth.signOut();
        setState(() => _error = 'Account removed or inactive.');
        return;
      }
      final subValid = vendor.isSubscriptionValid;

      await _cacheSession(
        role: role,
        vendorId: targetVendorId,
        refId: profile?.refId ?? '',
        plantCode: vendor.plantCode,
        subActive: subValid,
        subExpiresAt: vendor.expiresAt,
      );

      if (mounted) {
        context.go(subValid ? '/dashboard' : '/subscription-locked');
      }
    } on FirebaseAuthException catch (e) {
      String msg = e.message ?? 'Authentication failed (${e.code}).';
      if (e.code == 'email-already-in-use') {
        msg = 'This email is already registered. Please tap "Sign In" instead.';
      } else if (e.code == 'network-request-failed') {
        msg = 'No internet connection. Please try again.';
      }
      setState(() => _error = msg);
    } catch (e) {
      setState(() => _error = 'Unable to sign in: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                const Icon(Icons.water_drop_rounded, size: 54, color: AppTheme.primaryBlue),
                const SizedBox(height: 8),
                Text(
                  AppConstants.appName,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  'Secure Plant Management & Delivery',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey.shade600),
                ),
                const SizedBox(height: 20),
                const TabBar(
                  tabs: [
                    Tab(text: 'Staff / Customer'),
                    Tab(text: 'Plant Owner (Vendor)'),
                  ],
                ),
                const SizedBox(height: 16),
                Builder(
                  builder: (tabCtx) {
                    final tabController = DefaultTabController.of(tabCtx);
                    return AnimatedBuilder(
                      animation: tabController,
                      builder: (_, __) {
                        if (tabController.index == 0) {
                          // Tab 1: Staff / Customer (Mobile + 4-Digit PIN only)
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              controller: _scPhoneCtrl,
                              keyboardType: TextInputType.phone,
                              maxLength: 10,
                              decoration: const InputDecoration(
                                labelText: '10-digit Mobile Number',
                                prefixText: '+91 ',
                                prefixIcon: Icon(Icons.phone),
                                counterText: '',
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _scPinCtrl,
                              keyboardType: TextInputType.number,
                              maxLength: 4,
                              obscureText: _obscurePin,
                              decoration: InputDecoration(
                                labelText: '4-Digit PIN',
                                prefixIcon: const Icon(Icons.pin_outlined),
                                counterText: '',
                                suffixIcon: IconButton(
                                  icon: Icon(_obscurePin ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                                  onPressed: () => setState(() => _obscurePin = !_obscurePin),
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            FilledButton(
                              onPressed: _loading ? null : _submitStaffCustomer,
                              child: _loading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Text('Login'),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Ask your water plant owner for your 4-digit PIN.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                            ),
                          ],
                            ),
                          );
                        }
                        // Tab 2: Plant Owner (Vendor)
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_isVendorRegister) ...[
                              TextField(
                                controller: _plantNameCtrl,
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
                                  labelText: 'Owner Name',
                                  prefixIcon: Icon(Icons.person_outline),
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: _vendorPhoneCtrl,
                                keyboardType: TextInputType.phone,
                                maxLength: 10,
                                decoration: const InputDecoration(
                                  labelText: '10-digit Mobile Number *',
                                  prefixText: '+91 ',
                                  prefixIcon: Icon(Icons.phone),
                                  counterText: '',
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            TextField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(
                                labelText: 'Email Address',
                                prefixIcon: Icon(Icons.email_outlined),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _passCtrl,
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
                              onPressed: _loading ? null : _submitVendor,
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
                                    ? 'Already have an account? Sign In'
                                    : 'New Plant? Start 1-Month Free Trial',
                              ),
                            ),
                          ],
                          ),
                        );
                      },
                    );
                  },
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppTheme.dangerRed)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
