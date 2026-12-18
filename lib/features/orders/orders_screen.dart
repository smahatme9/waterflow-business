import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/enums.dart';
import '../../data/models/order_model.dart';
import '../../data/models/staff_model.dart';
import '../../data/repositories/providers.dart';
import '../deliveries/quick_delivery_sheet.dart';

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  Future<void> _placeOrderDialog(BuildContext context, WidgetRef ref, UserRole role) async {
    final customers = ref.read(customersProvider).valueOrNull ?? [];
    final products = ref.read(productsProvider).valueOrNull ?? [];
    if (customers.isEmpty || products.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please add a customer and product before placing an order.')),
        );
      }
      return;
    }

    final refId = ref.read(currentRefIdProvider);
    var selectedCustomer = (role == UserRole.customer && refId.isNotEmpty)
        ? (customers.where((c) => c.id == refId).firstOrNull ?? customers.first)
        : customers.first;
    var selectedProduct = products.first;
    final qtyCtrl = TextEditingController(text: '2');
    final noteCtrl = TextEditingController();

    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setState) => AlertDialog(
            title: const Text('New Water Order'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (role != UserRole.customer) ...[
                    DropdownButtonFormField(
                      isExpanded: true,
                      value: selectedCustomer,
                      decoration: const InputDecoration(labelText: 'Customer'),
                      items: customers
                          .map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(c.name, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => selectedCustomer = v);
                      },
                    ),
                    const SizedBox(height: 8),
                  ],
                  DropdownButtonFormField(
                    isExpanded: true,
                    value: selectedProduct,
                    decoration: const InputDecoration(labelText: 'Product'),
                    items: products
                        .map((p) => DropdownMenuItem(
                              value: p,
                              child: Text(p.name, overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => selectedProduct = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: qtyCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Quantity'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(labelText: 'Note (Optional)'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Place Order')),
            ],
          ),
        ),
      );

      if (ok == true) {
        try {
          final now = DateTime.now().millisecondsSinceEpoch;
          final qty = int.tryParse(qtyCtrl.text.trim()) ?? 1;
          final order = OrderModel(
            id: 'ord_$now',
            customerId: selectedCustomer.id,
            customerName: selectedCustomer.name,
            customerPhone: selectedCustomer.phone,
            productId: selectedProduct.id,
            productName: selectedProduct.name,
            quantity: qty > 0 ? qty : 1,
            status: OrderStatus.pending,
            scheduledAt: now,
            createdAt: now,
            note: noteCtrl.text.trim(),
          );
          // BUG-15: Do NOT fire showOrderAlarm on the submitter's own device;
          // Vendor/Staff devices trigger alarms via the RTDB pending-order stream.
          await ref.read(waterRepositoryProvider).saveOrder(order);
          triggerRefresh(ref);
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not place order: $e')),
            );
          }
        }
      }
    } finally {
      qtyCtrl.dispose();
      noteCtrl.dispose();
    }
  }

  Future<void> _assignStaffDialog(BuildContext context, WidgetRef ref, String orderId, List<StaffModel> staffList) async {
    final chosen = await showDialog<StaffModel>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Assign Delivery Staff'),
        children: staffList
            .map(
              (s) => SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, s),
                child: Text('${s.name} (${s.assignedVehicle})'),
              ),
            )
            .toList(),
      ),
    );
    if (chosen != null) {
      try {
        await ref.read(waterRepositoryProvider).updateOrderStatus(orderId, OrderStatus.assigned, staffId: chosen.id);
        triggerRefresh(ref);
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not assign staff: $e')),
          );
        }
      }
    }
  }

  /// Opens a pre-filled QuickDeliverySheet and marks the order delivered ONLY
  /// after the delivery entry is actually saved (BUG-15).
  Future<void> _markOrderDelivered(
    BuildContext context,
    WidgetRef ref,
    OrderModel order,
    List<CustomerModel> customers,
  ) async {
    try {
      final repo = ref.read(waterRepositoryProvider);
      final customer = customers.where((c) => c.id == order.customerId).firstOrNull ??
          await repo.getCustomerById(order.customerId);
      if (customer == null) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: AppTheme.dangerRed,
              content: Text('Customer record not found for this order.'),
            ),
          );
        }
        return;
      }
      if (!context.mounted) return;
      final saved = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => QuickDeliverySheet(
          customer: customer,
          initialProductId: order.productId,
          initialDelivered: order.quantity,
          initialReturned: 0,
        ),
      );
      if (saved == true) {
        await repo.updateOrderStatus(order.id, OrderStatus.delivered);
        triggerRefresh(ref);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Update failed: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(userRoleProvider);
    final refId = ref.watch(currentRefIdProvider);
    final ordersAsync = ref.watch(ordersProvider);
    final customers = ref.watch(customersProvider).valueOrNull ?? [];
    final staffList = role == UserRole.customer
        ? const <StaffModel>[]
        : (ref.watch(staffProvider).valueOrNull ?? []);
    final currentCustomerId = role == UserRole.customer
        ? (refId.isNotEmpty ? refId : (customers.isNotEmpty ? customers.first.id : null))
        : null;

    return Scaffold(
      appBar: AppBar(title: Text(role == UserRole.customer ? 'My Orders' : 'Orders')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _placeOrderDialog(context, ref, role),
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('New Order'),
      ),
      body: ordersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (allOrders) {
          final orders = currentCustomerId == null
              ? allOrders
              : allOrders.where((o) => o.customerId == currentCustomerId).toList();
          if (orders.isEmpty) {
            return const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No orders yet',
              message: 'Tap New Order to create a customer water request.',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            itemCount: orders.length,
            itemBuilder: (_, i) {
              final o = orders[i];
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text('${o.customerName} • ${o.quantity}x ${o.productName}', style: const TextStyle(fontWeight: FontWeight.bold)),
                          ),
                          Chip(
                            label: Text(o.status.label, style: const TextStyle(fontSize: 11)),
                            backgroundColor: o.status == OrderStatus.pending
                                ? AppTheme.warningAmber.withOpacity(0.15)
                                : AppTheme.primaryBlue.withOpacity(0.12),
                          ),
                        ],
                      ),
                      if (o.note.isNotEmpty) Text(o.note, style: TextStyle(color: Colors.grey.shade600)),
                      if (role != UserRole.customer) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            if (o.status == OrderStatus.pending)
                              FilledButton.tonal(
                                onPressed: () async {
                                  try {
                                    await ref.read(waterRepositoryProvider).updateOrderStatus(o.id, OrderStatus.accepted);
                                    triggerRefresh(ref);
                                  } catch (e) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Update failed: $e')),
                                      );
                                    }
                                  }
                                },
                                child: const Text('Accept'),
                              ),
                            if (role == UserRole.vendor && (o.status == OrderStatus.pending || o.status == OrderStatus.accepted))
                              OutlinedButton(
                                onPressed: staffList.isEmpty ? null : () => _assignStaffDialog(context, ref, o.id, staffList),
                                child: const Text('Assign Staff'),
                              ),
                            if (o.status != OrderStatus.delivered && o.status != OrderStatus.cancelled)
                              FilledButton(
                                onPressed: () => _markOrderDelivered(context, ref, o, customers),
                                child: const Text('Mark Delivered'),
                              ),
                            IconButton(
                              tooltip: 'Preview Full-Screen Alarm',
                              icon: const Icon(Icons.alarm),
                              onPressed: () => context.push('/alarm/${o.id}'),
                            ),
                          ],
                        ),
                      ],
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
