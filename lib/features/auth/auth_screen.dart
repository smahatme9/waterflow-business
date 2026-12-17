import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../data/demo_data/seed_data.dart';
import '../../data/models/enums.dart';
import '../../data/repositories/providers.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  String? _verificationId;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  Future<void> _enterApp({required bool demoMode}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.prefDemoMode, demoMode);
    await prefs.setString(AppConstants.prefLastRole, ref.read(userRoleProvider).key);
    ref.read(demoModeProvider.notifier).state = demoMode;
    if (demoMode) {
      ref.read(activeVendorIdProvider.notifier).state = SeedData.demoVendorId;
    } else {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        ref.read(activeVendorIdProvider.notifier).state = user.uid;
      }
    }
    ref.read(isAuthenticatedProvider.notifier).state = true;
    triggerRefresh(ref);
    if (mounted) context.go('/dashboard');
  }

  Future<void> _sendOtp() async {
    final phone = _phoneCtrl.text.trim();
    if (phone.length < 10) {
      setState(() => _error = 'Enter a valid 10-digit mobile number.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: phone.startsWith('+') ? phone : '+91$phone',
        verificationCompleted: (cred) async {
          await FirebaseAuth.instance.signInWithCredential(cred);
          await _enterApp(demoMode: false);
        },
        verificationFailed: (e) => setState(() => _error = e.message ?? 'OTP failed'),
        codeSent: (verId, _) => setState(() => _verificationId = verId),
        codeAutoRetrievalTimeout: (_) {},
      );
    } catch (_) {
      setState(() => _error = 'Firebase Auth is not configured yet. Use Local Demo Mode below.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verifyOtp() async {
    if (_verificationId == null || _otpCtrl.text.trim().length < 4) {
      setState(() => _error = 'Enter the OTP sent to your phone.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cred = PhoneAuthProvider.credential(
        verificationId: _verificationId!,
        smsCode: _otpCtrl.text.trim(),
      );
      await FirebaseAuth.instance.signInWithCredential(cred);
      await _enterApp(demoMode: false);
    } catch (e) {
      setState(() => _error = 'Invalid OTP: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedRole = ref.watch(userRoleProvider);
    final demoMode = ref.watch(demoModeProvider);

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
                'Select your role and sign in',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey.shade600),
              ),
              const SizedBox(height: 24),
              SegmentedButton<UserRole>(
                segments: const [
                  ButtonSegment(value: UserRole.vendor, label: Text('Vendor'), icon: Icon(Icons.store)),
                  ButtonSegment(value: UserRole.staff, label: Text('Staff'), icon: Icon(Icons.delivery_dining)),
                  ButtonSegment(value: UserRole.customer, label: Text('Customer'), icon: Icon(Icons.person)),
                ],
                selected: {selectedRole},
                onSelectionChanged: (s) => ref.read(userRoleProvider.notifier).state = s.first,
              ),
              const SizedBox(height: 20),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Local Demo Mode'),
                subtitle: const Text('Run offline with realistic seed data (no Firebase needed)'),
                value: demoMode,
                onChanged: (v) => ref.read(demoModeProvider.notifier).state = v,
              ),
              const SizedBox(height: 12),
              if (!demoMode) ...[
                TextField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Mobile Number',
                    prefixText: '+91 ',
                    prefixIcon: Icon(Icons.phone),
                  ),
                ),
                const SizedBox(height: 12),
                if (_verificationId != null) ...[
                  TextField(
                    controller: _otpCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Enter OTP',
                      prefixIcon: Icon(Icons.lock_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _loading ? null : _verifyOtp,
                    child: _loading ? const CircularProgressIndicator() : const Text('Verify OTP & Continue'),
                  ),
                ] else
                  FilledButton(
                    onPressed: _loading ? null : _sendOtp,
                    child: _loading ? const CircularProgressIndicator() : const Text('Send OTP'),
                  ),
              ] else
                FilledButton.icon(
                  onPressed: () => _enterApp(demoMode: true),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text('Continue as ${selectedRole.label} (Demo)'),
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
