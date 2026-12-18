import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants/app_constants.dart';
import '../../core/services/account_provision_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/enums.dart';
import '../../data/repositories/providers.dart';

class SubscriptionLockedScreen extends ConsumerWidget {
  const SubscriptionLockedScreen({super.key});

  Future<void> _payUpi(BuildContext context, String upiId, int amount, String planName) async {
    if (upiId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Admin UPI ID is not configured yet. Please send WhatsApp message.')),
      );
      return;
    }
    final uri = Uri.parse(
      AppFormatters.buildUpiUri(
        upiId: upiId.trim(),
        payeeName: 'WaterFlow Business',
        amount: amount.toDouble(),
        note: 'WaterFlow $planName',
      ),
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _sendWhatsAppProof(BuildContext context, String supportWa, String plantCode, String vendorId) async {
    final cleanPhone = supportWa.replaceAll(RegExp(r'\D'), '');
    if (cleanPhone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Support WhatsApp number is not configured yet.')),
      );
      return;
    }
    final msg = Uri.encodeComponent(
      'Hello WaterFlow Support, I want to renew my plan.\nPlant Code: ${plantCode.isNotEmpty ? plantCode : vendorId}\nI am attaching the payment screenshot.',
    );
    final uri = Uri.parse('https://wa.me/$cleanPhone?text=$msg');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _refreshStatus(BuildContext context, WidgetRef ref) async {
    try {
      final vendor = await ref.read(waterRepositoryProvider).getVendor();
      final subValid = vendor.isSubscriptionValid;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(AppConstants.prefSubActive, subValid);
      await prefs.setInt(AppConstants.prefSubExpiresAt, vendor.expiresAt);
      ref.read(subscriptionExpiresAtProvider.notifier).state = vendor.expiresAt;
      ref.read(subscriptionActiveProvider.notifier).state = subValid;
      if (subValid && context.mounted) {
        context.go('/dashboard');
      } else if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Subscription is still inactive. Contact support if already paid.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not check status: $e')),
        );
      }
    }
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    await AccountProvisionService.signOutAndClearSession(ref);
    if (context.mounted) context.go('/auth');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(userRoleProvider);
    final config = ref.watch(appConfigProvider).valueOrNull;
    final plantCode = ref.watch(plantCodeProvider);
    final vendorId = ref.watch(activeVendorIdProvider);
    final isVendor = role == UserRole.vendor;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Icon(
                isVendor ? Icons.lock_clock_rounded : Icons.pause_circle_outline_rounded,
                size: 68,
                color: AppTheme.dangerRed,
              ),
              const SizedBox(height: 16),
              Text(
                isVendor
                    ? 'Plan Expired / Renew Subscription'
                    : (role == UserRole.staff ? 'Access Paused' : 'Service Paused'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                isVendor
                    ? 'Your WaterFlow Business subscription has expired or is paused. Renew below to continue using all features.'
                    : 'Your water plant owner\'s account is currently paused or expired. Please contact your plant owner.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey.shade700),
              ),
              const SizedBox(height: 24),
              if (isVendor) ...[
                _PlanCard(
                  title: '4 Months Plan',
                  price: '₹999',
                  subtitle: '120 days full access • Unlimited customers & staff',
                  onPay: () => _payUpi(context, config?.upiId ?? '', AppConstants.plan4MPrice, '4 Months Plan'),
                ),
                const SizedBox(height: 12),
                _PlanCard(
                  title: '12 Months Plan (Best Value)',
                  price: '₹1,999',
                  subtitle: '365 days full access • Save ₹998 vs 4-month plan',
                  highlighted: true,
                  onPay: () => _payUpi(context, config?.upiId ?? '', AppConstants.plan12MPrice, '12 Months Plan'),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => _sendWhatsAppProof(context, config?.supportWhatsApp ?? '', plantCode, vendorId),
                  icon: const Icon(Icons.chat),
                  label: const Text('Send Payment Screenshot on WhatsApp'),
                ),
                const SizedBox(height: 8),
                Text(
                  'Your plant will be reactivated promptly after payment verification.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => _refreshStatus(context, ref),
                icon: const Icon(Icons.refresh),
                label: const Text('Check Renewal Status'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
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
}

class _PlanCard extends StatelessWidget {
  final String title;
  final String price;
  final String subtitle;
  final bool highlighted;
  final VoidCallback onPay;

  const _PlanCard({
    required this.title,
    required this.price,
    required this.subtitle,
    this.highlighted = false,
    required this.onPay,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: highlighted ? AppTheme.primaryBlue : Colors.grey.shade300,
          width: highlighted ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
                Text(price, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.primaryBlue)),
              ],
            ),
            const SizedBox(height: 4),
            Text(subtitle, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onPay,
                icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
                label: Text('Pay $price via UPI'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
