import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/delivery_model.dart';
import '../../data/models/enums.dart';
import '../../data/repositories/providers.dart';
import 'quick_delivery_sheet.dart';

class DeliveriesScreen extends ConsumerStatefulWidget {
  const DeliveriesScreen({super.key});

  /// Filters customers for the Quick Delivery selector dialog by name or phone (BUG-20).
  static List<CustomerModel> filterCustomersForQuery(
    List<CustomerModel> customers,
    String query,
  ) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return customers;
    return customers
        .where(
          (c) =>
              c.name.toLowerCase().contains(q) ||
              c.phone.toLowerCase().contains(q),
        )
        .toList();
  }

  @override
  ConsumerState<DeliveriesScreen> createState() => _DeliveriesScreenState();
}

class _DeliveriesScreenState extends ConsumerState<DeliveriesScreen> {
  bool _busy = false;

  Future<void> _pickCustomerAndDeliver(List<CustomerModel> customers) async {
    final searchCtrl = TextEditingController();
    CustomerModel? chosen;
    try {
      chosen = await showDialog<CustomerModel>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) {
            final filtered = DeliveriesScreen.filterCustomersForQuery(
              customers,
              searchCtrl.text,
            );
            return AlertDialog(
              title: const Text('Select Customer'),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: searchCtrl,
                      autofocus: false,
                      decoration: InputDecoration(
                        hintText: 'Search by name or phone...',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: searchCtrl.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () {
                                  searchCtrl.clear();
                                  setLocal(() {});
                                },
                              )
                            : null,
                        isDense: true,
                      ),
                      onChanged: (_) => setLocal(() {}),
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: filtered.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: Text('No matching customers found.'),
                            )
                          : ListView.builder(
                              shrinkWrap: true,
                              itemCount: filtered.length,
                              itemBuilder: (_, idx) {
                                final c = filtered[idx];
                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                                  title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  subtitle: Text(
                                    '${c.phone} • ${c.address} • Jars: ${c.totalJarsInUse}',
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                  ),
                                  onTap: () => Navigator.pop(ctx, c),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      searchCtrl.dispose();
    }
    if (chosen != null && mounted) {
      showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => QuickDeliverySheet(customer: chosen!),
      );
    }
  }

  Future<void> _confirmAndDelete(DeliveryModel d) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Delivery?'),
        content: Text(
          'Delete delivery for "${d.customerName}" (${AppFormatters.currency(d.billTotal)})? '
          'This will revert customer due amount, jar balance, and inventory in-use counts.',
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
      await ref.read(waterRepositoryProvider).deleteDelivery(d);
      triggerRefresh(ref);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not delete delivery: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(userRoleProvider);
    final canLogDelivery = role == UserRole.vendor || role == UserRole.staff;
    final canDelete = role == UserRole.vendor;
    final deliveriesAsync = ref.watch(deliveriesProvider);
    final customers = ref.watch(customersProvider).valueOrNull ?? [];

    return Scaffold(
      appBar: AppBar(title: const Text('Deliveries Ledger')),
      floatingActionButton: canLogDelivery
          ? FloatingActionButton.extended(
              onPressed: customers.isEmpty ? null : () => _pickCustomerAndDeliver(customers),
              icon: const Icon(Icons.add),
              label: const Text('Quick Delivery'),
            )
          : null,
      body: deliveriesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.local_shipping_outlined,
              title: 'No deliveries yet',
              message: 'Tap Quick Delivery to log jars delivered and returned.',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            itemCount: list.length,
            itemBuilder: (_, i) {
              final d = list[i];
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(d.customerName, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${d.timestamp > 0 ? AppFormatters.displayDateTime(DateTime.fromMillisecondsSinceEpoch(d.timestamp)) : d.dateKey} • +${d.totalDelivered} / -${d.totalReturned} • ${d.paymentMode.label}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(AppFormatters.currency(d.billTotal), style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text('Paid ${AppFormatters.currency(d.amountPaid)}', style: const TextStyle(fontSize: 11, color: AppTheme.successGreen)),
                        ],
                      ),
                      if (canDelete)
                        IconButton(
                          tooltip: 'Delete Delivery',
                          icon: const Icon(Icons.delete_outline, size: 20),
                          onPressed: _busy ? null : () => _confirmAndDelete(d),
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
