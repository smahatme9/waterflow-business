import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_constants.dart';
import '../../data/repositories/providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final demoMode = ref.watch(demoModeProvider);
    final role = ref.watch(userRoleProvider);
    final vendor = ref.watch(vendorProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.store),
              title: Text(vendor?.businessName ?? 'WaterFlow Business'),
              subtitle: Text('${vendor?.city ?? ''}, ${vendor?.state ?? ''} • UPI: ${vendor?.upiId ?? 'Not set'}'),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Local Demo Mode'),
                  subtitle: const Text('Disable to connect live Firebase RTDB'),
                  value: demoMode,
                  onChanged: (v) async {
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setBool(AppConstants.prefDemoMode, v);
                    ref.read(demoModeProvider.notifier).state = v;
                    triggerRefresh(ref);
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: const Text('Active Role'),
                  trailing: Text(role.label),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () {
              ref.read(isAuthenticatedProvider.notifier).state = false;
              context.go('/auth');
            },
            icon: const Icon(Icons.logout),
            label: const Text('Sign Out / Switch Role'),
          ),
        ],
      ),
    );
  }
}
