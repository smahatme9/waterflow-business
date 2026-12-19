import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/enums.dart';
import '../../data/repositories/providers.dart';
import '../deliveries/quick_delivery_sheet.dart';

class CustomerDetailScreen extends ConsumerStatefulWidget {
  final String customerId;
  const CustomerDetailScreen({super.key, required this.customerId});

  @override
  ConsumerState<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends ConsumerState<CustomerDetailScreen> {
  bool _busy = false;

  Future<void> _confirmAndDelete(CustomerModel customer) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Customer?'),
        content: Text(
          'Permanently delete "${customer.name}" and disable their linked login profile?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;

    setState(() => _busy = true);
    try {
      final repo = ref.read(waterRepositoryProvider);
      final isDemo = ref.read(demoModeProvider);
      await repo.deleteCustomer(customer.id);
      if (customer.authUid.isNotEmpty) {
        await repo.deleteUserProfile(customer.authUid);
      }
      if (customer.pin.length == 4 && customer.phone.trim().isNotEmpty) {
        await ref.read(accountProvisionServiceProvider).deleteStaffOrCustomerAuth(
              phone: customer.phone,
              pin: customer.pin,
              isDemo: isDemo,
            );
      }
      triggerRefresh(ref);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not delete customer: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(userRoleProvider);
    final isVendor = role == UserRole.vendor;
    final isStaff = role == UserRole.staff;
    final canEdit = isVendor || isStaff;
    final canDelete = isVendor; // Staff must NOT see Delete Customer (BUG-11)
    final canRecordDelivery = isVendor || isStaff;

    final customers = ref.watch(customersProvider).valueOrNull ?? [];
    final customer = customers.where((c) => c.id == widget.customerId).firstOrNull;
    final deliveries = (ref.watch(deliveriesProvider).valueOrNull ?? [])
        .where((d) => d.customerId == widget.customerId)
        .toList();

    if (customer == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Customer')),
        body: const Center(child: Text('Customer not found.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(customer.name),
        actions: [
          if (canEdit)
            IconButton(
              tooltip: 'Edit Customer',
              icon: const Icon(Icons.edit_outlined),
              onPressed: _busy ? null : () => context.push('/customers/edit/${customer.id}'),
            ),
          if (canDelete)
            IconButton(
              tooltip: 'Delete Customer',
              icon: const Icon(Icons.delete_outline),
              onPressed: _busy ? null : () => _confirmAndDelete(customer),
            ),
        ],
      ),
      floatingActionButton: canRecordDelivery
          ? FloatingActionButton.extended(
              onPressed: _busy
                  ? null
                  : () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        useSafeArea: true,
                        builder: (_) => QuickDeliverySheet(customer: customer),
                      );
                    },
              icon: const Icon(Icons.add),
              label: const Text('Record Delivery'),
            )
          : null,
      body: ListView(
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
                        if (customer.pin.isNotEmpty)
                          Text('Login PIN: ${customer.pin}', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                        const SizedBox(height: 8),
                        Text(
                          customer.dueAmount < 0
                              ? 'Advance Credit: ${AppFormatters.currency(customer.dueAmount.abs())}'
                              : 'Due: ${AppFormatters.currency(customer.dueAmount)}',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: customer.dueAmount > 0 ? AppTheme.dangerRed : AppTheme.successGreen,
                          ),
                        ),
                        Text('Jars in use: ${customer.totalJarsInUse}'),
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
          const SizedBox(height: 16),
          Text('Recent Deliveries', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (deliveries.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No deliveries recorded yet.'))),
          for (final d in deliveries)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text('${d.timestamp > 0 ? AppFormatters.displayDateTime(DateTime.fromMillisecondsSinceEpoch(d.timestamp)) : d.dateKey} • ${d.totalDelivered} delivered / ${d.totalReturned} returned'),
                subtitle: Text('${d.paymentMode.label} • Paid ${AppFormatters.currency(d.amountPaid)}'),
                trailing: Text(AppFormatters.currency(d.billTotal), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
        ],
      ),
    );
  }
}
