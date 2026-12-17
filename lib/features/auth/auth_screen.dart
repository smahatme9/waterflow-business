import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/enums.dart';
import '../../data/models/vendor_model.dart';
import '../../data/repositories/providers.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _isRegister = false;
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    final phone = _phoneCtrl.text.trim();
    final name = _nameCtrl.text.trim();
    final role = ref.read(userRoleProvider);

    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    if (pass.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters.');
      return;
    }
    if (_isRegister && phone.replaceAll(RegExp(r'\D'), '').length < 10) {
      setState(() => _error = 'Enter a valid 10-digit mobile number.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final auth = FirebaseAuth.instance;
      final UserCredential cred;
      if (_isRegister) {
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

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(AppConstants.prefDemoMode, false);
      await prefs.setString(AppConstants.prefLastRole, role.key);

      ref.read(demoModeProvider.notifier).state = false;
      ref.read(activeVendorIdProvider.notifier).state = user.uid;

      if (_isRegister && role == UserRole.vendor) {
        final fallbackName = email.split('@').first;
        try {
          await ref
              .read(waterRepositoryProvider)
              .saveVendor(
                VendorModel(
                  id: user.uid,
                  businessName: name.isNotEmpty ? name : fallbackName,
                  ownerName: name.isNotEmpty ? name : fallbackName,
                  phone: phone.startsWith('+91') ? phone : '+91$phone',
                  upiId: '',
                  address: '',
                  state: 'Maharashtra',
                  city: '',
                  createdAt: DateTime.now().millisecondsSinceEpoch,
                ),
              )
              .timeout(const Duration(seconds: 8));
        } catch (_) {
          // Never hang on login if RTDB rules/URL are still initializing.
        }
      }

      ref.read(isAuthenticatedProvider.notifier).state = true;
      triggerRefresh(ref);
      if (mounted) context.go('/dashboard');
    } on FirebaseAuthException catch (e) {
      setState(() => _error = e.message ?? 'Authentication failed (${e.code}).');
    } catch (e) {
      setState(() => _error = 'Unable to sign in: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedRole = ref.watch(userRoleProvider);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              const Icon(Icons.water_drop_rounded, size: 54, color: AppTheme.primaryBlue),
              const SizedBox(height: 8),
              Text(
                AppConstants.appName,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                'Select your role and ${_isRegister ? 'create an account' : 'sign in'}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey.shade600),
              ),
              const SizedBox(height: 24),
              SegmentedButton<UserRole>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 6, vertical: 10)),
                ),
                segments: const [
                  ButtonSegment(
                    value: UserRole.vendor,
                    label: Text('Vendor', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  ButtonSegment(
                    value: UserRole.staff,
                    label: Text('Staff', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  ButtonSegment(
                    value: UserRole.customer,
                    label: Text('Customer', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ],
                selected: {selectedRole},
                onSelectionChanged: (s) => ref.read(userRoleProvider.notifier).state = s.first,
              ),
              const SizedBox(height: 20),
              if (_isRegister) ...[
                TextField(
                  controller: _nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: selectedRole == UserRole.vendor ? 'Business / Plant Name' : 'Full Name',
                    prefixIcon: const Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Mobile Number (Required)',
                    prefixText: '+91 ',
                    prefixIcon: Icon(Icons.phone),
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
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(_isRegister ? 'Create Account' : 'Sign In'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _loading
                    ? null
                    : () => setState(() {
                          _isRegister = !_isRegister;
                          _error = null;
                        }),
                child: Text(
                  _isRegister
                      ? 'Already have an account? Sign In'
                      : 'New here? Create Account',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: AppTheme.dangerRed)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
