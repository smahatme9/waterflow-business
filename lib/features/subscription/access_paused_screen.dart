import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/enums.dart';
import '../../data/repositories/providers.dart';

class AccessPausedScreen extends ConsumerWidget {
  const AccessPausedScreen({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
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
    if (context.mounted) context.go('/auth');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(userRoleProvider);
    final reason = ref.watch(accessReasonProvider);
    final isCustomer = role == UserRole.customer;
    final title = isCustomer ? 'Service Paused' : 'Access Paused';

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        top: false,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.pause_circle_outline, size: 64, color: AppTheme.dangerRed),
                const SizedBox(height: 16),
                Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  reason.isNotEmpty
                      ? reason
                      : 'Please contact your water plant owner to reactivate access.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey.shade700),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: () async {
                    final uid = FirebaseAuth.instance.currentUser?.uid;
                    if (uid == null) return;
                    try {
                      final result = await ref.read(saasServiceProvider).resolveUserAccess(uid);
                      ref.read(accessStatusProvider.notifier).state = result.statusKey;
                      ref.read(accessReasonProvider.notifier).state = result.reason;
                      if (context.mounted) context.go(result.route);
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Could not refresh: $e')),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Check Again'),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => _signOut(context, ref),
                  icon: const Icon(Icons.logout),
                  label: const Text('Sign Out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
