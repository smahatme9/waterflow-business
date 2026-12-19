import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/services/account_provision_service.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/providers.dart';

/// Full-screen gate shown to non-admin users when `appConfig.maintenanceMode`
/// is enabled or `appConfig.minVersionCode` exceeds the installed app version.
class AppBlockedScreen extends ConsumerWidget {
  final String reason; // 'maintenance' | 'update'
  const AppBlockedScreen({super.key, required this.reason});

  bool get _isMaintenance => reason == 'maintenance';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = _isMaintenance ? 'Under Maintenance' : 'Please Update the App';
    final message = _isMaintenance
        ? 'WaterFlow Business is temporarily undergoing scheduled maintenance. Please check back shortly.'
        : 'A newer version of WaterFlow Business is required to continue. Please update the app to proceed.';
    final icon = _isMaintenance ? Icons.build_circle_outlined : Icons.system_update_outlined;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(icon, size: 72, color: AppTheme.primaryBlue),
                  const SizedBox(height: 20),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 28),
                  FilledButton.icon(
                    onPressed: () {
                      ref.invalidate(appConfigProvider);
                      triggerRefresh(ref);
                    },
                    icon: const Icon(Icons.refresh),
                    label: const Text('Check Again'),
                  ),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: () async {
                      await AccountProvisionService.signOutAndClearSession(ref);
                      if (context.mounted) {
                        GoRouter.maybeOf(context)?.go('/auth');
                      }
                    },
                    icon: const Icon(Icons.logout),
                    label: const Text('Sign Out'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
