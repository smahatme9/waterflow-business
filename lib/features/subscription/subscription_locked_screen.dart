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

class SubscriptionLockedScreen extends ConsumerStatefulWidget {
  const SubscriptionLockedScreen({super.key});

  @override
  ConsumerState<SubscriptionLockedScreen> createState() => _SubscriptionLockedScreenState();
}

class _SubscriptionLockedScreenState extends ConsumerState<SubscriptionLockedScreen> {
  bool _checking = false;
  bool _vendorNotFound = false;
  bool _blockedByAdmin = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadVendorLockReason();
    });
  }

  Future<void> _loadVendorLockReason() async {
    try {
      final vendor = await ref.read(waterRepositoryProvider).getVendorOrNull();
      if (!mounted) return;
      if (vendor == null) {
        setState(() {
          _vendorNotFound = true;
          _blockedByAdmin = false;
        });
      } else {
        setState(() {
          _vendorNotFound = false;
          _blockedByAdmin = !vendor.isActive;
        });
      }
    } catch (_) {
      // Keep default locked UI on offline/transient error.
    }
  }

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

  Future<void> _sendWhatsAppSupport(
    BuildContext context,
    String supportWa,
    String plantCode,
    String vendorId, {
    required bool isSuspended,
  }) async {
    final cleanPhone = supportWa.replaceAll(RegExp(r'\D'), '');
    if (cleanPhone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Support WhatsApp number is not configured yet.')),
      );
      return;
    }
    final plantLabel = plantCode.isNotEmpty ? plantCode : vendorId;
    final rawMsg = isSuspended
        ? 'Hello WaterFlow Support, my plant account is suspended.\nPlant Code: $plantLabel\nPlease help review my account.'
        : 'Hello WaterFlow Support, I want to renew my plan.\nPlant Code: $plantLabel\nI am attaching the payment screenshot.';
    final uri = Uri.parse('https://wa.me/$cleanPhone?text=${Uri.encodeComponent(rawMsg)}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _refreshStatus() async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final vendor = await ref.read(waterRepositoryProvider).getVendorOrNull();
      final prefs = await SharedPreferences.getInstance();
      if (vendor == null) {
        await prefs.setBool(AppConstants.prefSubActive, false);
        await prefs.setInt(AppConstants.prefSubExpiresAt, 0);
        ref.read(subscriptionExpiresAtProvider.notifier).state = 0;
        ref.read(subscriptionActiveProvider.notifier).state = false;
        if (mounted) {
          setState(() {
            _vendorNotFound = true;
            _blockedByAdmin = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: AppTheme.dangerRed,
              content: Text('Plant account not found or has been removed. Please sign out and contact support.'),
            ),
          );
        }
        return;
      }

      final subValid = vendor.isSubscriptionValid;
      await prefs.setBool(AppConstants.prefSubActive, subValid);
      await prefs.setInt(AppConstants.prefSubExpiresAt, vendor.expiresAt);
      ref.read(subscriptionExpiresAtProvider.notifier).state = vendor.expiresAt;
      ref.read(subscriptionActiveProvider.notifier).state = subValid;
      if (mounted) {
        setState(() {
          _vendorNotFound = false;
          _blockedByAdmin = !vendor.isActive;
        });
      }
      if (subValid && mounted) {
        GoRouter.maybeOf(context)?.go('/dashboard');
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              !vendor.isActive
                  ? 'Your account is suspended by Admin. Please contact support.'
                  : 'Subscription is still inactive. Contact support if already paid.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not check status: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _signOut() async {
    await AccountProvisionService.signOutAndClearSession(ref);
    if (mounted) GoRouter.maybeOf(context)?.go('/auth');
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(userRoleProvider);
    final config = ref.watch(appConfigProvider).valueOrNull;
    final plantCode = ref.watch(plantCodeProvider);
    final vendorId = ref.watch(activeVendorIdProvider);
    final isVendor = role == UserRole.vendor;

    final IconData headerIcon;
    final String headerTitle;
    final String headerMessage;
    if (_vendorNotFound) {
      headerIcon = Icons.error_outline_rounded;
      headerTitle = 'Plant Account Not Found';
      headerMessage =
          'Your water plant account could not be found or has been removed. Please sign out and contact support.';
    } else if (_blockedByAdmin) {
      headerIcon = Icons.block_rounded;
      headerTitle = isVendor
          ? 'Account Suspended by Admin'
          : (role == UserRole.staff ? 'Access Paused' : 'Service Paused');
      headerMessage = isVendor
          ? 'Your WaterFlow Business plant account has been suspended by the administrator. Please contact support for assistance.'
          : 'Your water plant owner\'s account is currently suspended. Please contact your plant owner.';
    } else if (isVendor) {
      headerIcon = Icons.lock_clock_rounded;
      headerTitle = 'Plan Expired / Renew Subscription';
      headerMessage =
          'Your WaterFlow Business subscription has expired or is paused. Renew below to continue using all features.';
    } else {
      headerIcon = Icons.pause_circle_outline_rounded;
      headerTitle = role == UserRole.staff ? 'Access Paused' : 'Service Paused';
      headerMessage =
          'Your water plant owner\'s account is currently paused or expired. Please contact your plant owner.';
    }

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Icon(
                headerIcon,
                size: 68,
                color: AppTheme.dangerRed,
              ),
              const SizedBox(height: 16),
              Text(
                headerTitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                headerMessage,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey.shade700),
              ),
              const SizedBox(height: 24),
              if (isVendor && !_vendorNotFound && !_blockedByAdmin) ...[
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
                  onPressed: () => _sendWhatsAppSupport(
                    context,
                    config?.supportWhatsApp ?? '',
                    plantCode,
                    vendorId,
                    isSuspended: false,
                  ),
                  icon: const Icon(Icons.chat),
                  label: const Text('Send Payment Screenshot on WhatsApp'),
                ),
                const SizedBox(height: 8),
                Text(
                  'Your plant will be reactivated promptly after payment verification.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ] else if (isVendor && _blockedByAdmin) ...[
                FilledButton.icon(
                  onPressed: () => _sendWhatsAppSupport(
                    context,
                    config?.supportWhatsApp ?? '',
                    plantCode,
                    vendorId,
                    isSuspended: true,
                  ),
                  icon: const Icon(Icons.chat),
                  label: const Text('Contact Support on WhatsApp'),
                ),
              ],
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _checking ? null : _refreshStatus,
                icon: const Icon(Icons.refresh),
                label: Text(_checking ? 'Checking...' : 'Check Renewal Status'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _signOut,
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
