import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_helpers.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/enums.dart';
import '../../data/repositories/providers.dart';
import '../deliveries/quick_delivery_sheet.dart';

class CustomerDetailScreen extends ConsumerWidget {
  final String customerId;
  const CustomerDetailScreen({super.key, required this.customerId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(userRoleProvider);
    final customers = ref.watch(customersProvider).valueOrNull ?? [];
    final customer = customers.where((c) => c.id == customerId).firstOrNull;
    final deliveries = (ref.watch(deliveriesProvider).valueOrNull ?? [])
        .where((d) => d.customerId == customerId)
        .toList();

    if (customer == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Customer')),
        body: const Center(child: Text('Customer not found.')),
      );
    }

    final canManage = role == UserRole.vendor || role == UserRole.admin;

    return Scaffold(
      appBar: AppBar(
        title: Text(customer.name),
        actions: [
          if (canManage) ...[
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.push('/customers/edit/${customer.id}'),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                try {
                  await ref
                      .read(waterRepositoryProvider)
                      .deleteCustomer(customer.id)
                      .timeout(const Duration(seconds: 12));
                  triggerRefresh(ref);
                  if (context.mounted) context.pop();
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not delete: $e')),
                    );
                  }
                }
              },
            ),
          ],
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            builder: (_) => QuickDeliverySheet(customer: customer),
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('Record Delivery'),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    QrImageView(data: customer.qrCodeId, size: 84),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(customer.phone, style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text('${customer.address}, ${customer.city}'),
                          const SizedBox(height: 8),
                          Text(
                            'Due: ${AppFormatters.currency(customer.dueAmount)}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: customer.dueAmount > 0 ? AppTheme.dangerRed : AppTheme.successGreen,
                            ),
                          ),
                          Text('Jars in use: ${customer.totalJarsInUse}'),
                          if (canManage && customer.pin.isNotEmpty)
                            Text('Login PIN: ${customer.pin}', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => launchUrl(Uri.parse('tel:${customer.phone}')),
                    icon: const Icon(Icons.call),
                    label: const Text('Call'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => context.push('/customers/${customer.id}/card'),
                    icon: const Icon(Icons.calendar_month),
                    label: const Text('Monthly Card'),
                  ),
                ),
              ],
            ),
            if (canManage) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final vendor = ref.read(vendorProvider).valueOrNull;
                  final msg = AuthHelpers.buildMemberLoginMessage(
                    businessName: vendor?.businessName ?? 'WaterFlow Business',
                    memberName: customer.name,
                    roleLabel: 'Customer',
                    plantCode: vendor?.plantCode ?? ref.read(activePlantCodeProvider),
                    phone: customer.phone,
                    pin: customer.pin.isNotEmpty ? customer.pin : 'Ask Plant Owner',
                  );
                  final url = AuthHelpers.buildWhatsAppShareUrl(phone: customer.phone, message: msg);
                  await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
                },
                icon: const Icon(Icons.chat, color: Colors.green),
                label: const Text('Share Login on WhatsApp'),
              ),
            ],
            const SizedBox(height: 16),
            Text('Recent Deliveries', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (deliveries.isEmpty)
              const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No deliveries recorded yet.'))),
            for (final d in deliveries)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(
                    '${d.timestamp > 0 ? AppFormatters.displayDateTime(DateTime.fromMillisecondsSinceEpoch(d.timestamp)) : d.dateKey} • ${d.totalDelivered} delivered / ${d.totalReturned} returned',
                  ),
                  subtitle: Text('${d.paymentMode.label} • Paid ${AppFormatters.currency(d.amountPaid)}'),
                  trailing: Text(AppFormatters.currency(d.billTotal), style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
