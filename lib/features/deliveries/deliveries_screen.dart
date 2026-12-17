import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/models/customer_model.dart';
import '../../data/repositories/providers.dart';
import 'quick_delivery_sheet.dart';

class DeliveriesScreen extends ConsumerWidget {
  const DeliveriesScreen({super.key});

  Future<void> _pickCustomerAndDeliver(BuildContext context, List<CustomerModel> customers) async {
    final chosen = await showDialog<CustomerModel>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Select Customer'),
        children: customers
            .map(
              (c) => SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, c),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text('${c.address} • Jars: ${c.totalJarsInUse}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
    if (chosen != null && context.mounted) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => QuickDeliverySheet(customer: chosen),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deliveriesAsync = ref.watch(deliveriesProvider);
    final customers = ref.watch(customersProvider).valueOrNull ?? [];

    return Scaffold(
      appBar: AppBar(title: const Text('Deliveries Ledger')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: customers.isEmpty ? null : () => _pickCustomerAndDeliver(context, customers),
        icon: const Icon(Icons.add),
        label: const Text('Quick Delivery'),
      ),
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
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: () async {
                          await ref.read(waterRepositoryProvider).deleteDelivery(d);
                          triggerRefresh(ref);
                        },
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
