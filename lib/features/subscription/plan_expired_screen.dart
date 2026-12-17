import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_helpers.dart';
import '../../core/utils/formatters.dart';
import '../../data/repositories/providers.dart';

class PlanExpiredScreen extends ConsumerWidget {
  const PlanExpiredScreen({super.key});

  Future<void> _launchUpi(BuildContext context, String upiId, double amount, String note) async {
    if (upiId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('UPI ID not configured yet. Please contact support on WhatsApp.')),
      );
      return;
    }
    final uri = Uri.parse(
      AppFormatters.buildUpiUri(
        upiId: upiId.trim(),
        payeeName: 'WaterFlow Business',
        amount: amount,
        note: note,
      ),
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _launchWhatsApp(BuildContext context, String supportWa, String vendorId, String plantCode) async {
    final msg = 'Namaste WaterFlow Support, I have paid for plan renewal.\nVendor ID: $vendorId\nPlant Code: $plantCode\nAttaching payment screenshot.';
    final url = AuthHelpers.buildWhatsAppShareUrl(
      phone: supportWa.isNotEmpty ? supportWa : '919999999999',
      message: msg,
    );
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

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
    final config = ref.watch(appConfigProvider).valueOrNull;
    final reason = ref.watch(accessReasonProvider);
    final vendorId = ref.watch(activeVendorIdProvider);
    final plantCode = ref.watch(activePlantCodeProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Plan Expired / Renew')),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.lock_clock_outlined, size: 60, color: AppTheme.dangerRed),
              const SizedBox(height: 12),
              Text(
                'Plan Expired / Renew Subscription',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                reason.isNotEmpty
                    ? reason
                    : 'Your WaterFlow Business subscription has ended. Renew below to restore full access.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade700),
              ),
              const SizedBox(height: 20),
              _planCard(
                context,
                title: '4 Months Plan',
                price: '₹999',
                subtitle: '120 days full access • Unlimited customers & deliveries',
                onPay: () => _launchUpi(context, config?.upiId ?? '', 999, 'WaterFlow 4M Renewal'),
              ),
              const SizedBox(height: 12),
              _planCard(
                context,
                title: '12 Months Plan',
                price: '₹1,999',
                subtitle: '365 days full access • Best value annual plan',
                highlight: true,
                onPay: () => _launchUpi(context, config?.upiId ?? '', 1999, 'WaterFlow 12M Renewal'),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.green.shade700),
                onPressed: () => _launchWhatsApp(
                  context,
                  config?.supportWhatsApp ?? '',
                  vendorId,
                  plantCode,
                ),
                icon: const Icon(Icons.chat),
                label: const Text('Send Screenshot Proof on WhatsApp'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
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
                        SnackBar(content: Text('Could not refresh status: $e')),
                      );
                    }
                  }
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh Subscription Status'),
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
    );
  }

  Widget _planCard(
    BuildContext context, {
    required String title,
    required String price,
    required String subtitle,
    required VoidCallback onPay,
    bool highlight = false,
  }) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: highlight ? AppTheme.primaryBlue : Colors.grey.shade300,
          width: highlight ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                Text(price, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppTheme.primaryBlue)),
              ],
            ),
            const SizedBox(height: 4),
            Text(subtitle, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onPay,
              icon: const Icon(Icons.account_balance_wallet_outlined),
              label: Text('Pay $price via UPI'),
            ),
          ],
        ),
      ),
    );
  }
}
