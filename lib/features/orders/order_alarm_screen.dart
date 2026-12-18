import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/enums.dart';
import '../../data/repositories/providers.dart';

class OrderAlarmScreen extends ConsumerStatefulWidget {
  final String orderId;
  const OrderAlarmScreen({super.key, required this.orderId});

  @override
  ConsumerState<OrderAlarmScreen> createState() => _OrderAlarmScreenState();
}

class _OrderAlarmScreenState extends ConsumerState<OrderAlarmScreen> {
  @override
  void initState() {
    super.initState();
    ref.read(alarmScreenChannelProvider).showOnLock(true);
  }

  @override
  void dispose() {
    ref.read(alarmScreenChannelProvider).showOnLock(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final order = (ref.watch(ordersProvider).valueOrNull ?? [])
        .where((o) => o.id == widget.orderId)
        .firstOrNull;

    return Scaffold(
      backgroundColor: AppTheme.deepNavy,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const SizedBox(height: 12),
              Column(
                children: [
                  const Icon(Icons.notifications_active, size: 76, color: AppTheme.aquaAccent),
                  const SizedBox(height: 20),
                  const Text(
                    'INCOMING WATER ORDER',
                    style: TextStyle(color: Colors.white70, letterSpacing: 1.8, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    order?.customerName ?? 'New Customer Order',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    order != null ? '${order.quantity}x ${order.productName}' : 'Order #${widget.orderId}',
                    style: const TextStyle(color: AppTheme.aquaAccent, fontSize: 20),
                  ),
                  if (order?.note.isNotEmpty ?? false) ...[
                    const SizedBox(height: 8),
                    Text(order!.note, style: const TextStyle(color: Colors.white70)),
                  ],
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: AppTheme.dangerRed),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      onPressed: () async {
                        try {
                          await ref.read(waterRepositoryProvider).updateOrderStatus(widget.orderId, OrderStatus.cancelled);
                          await ref.read(alarmScreenChannelProvider).showOnLock(false);
                          triggerRefresh(ref);
                          if (context.mounted) context.pop();
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not dismiss order: $e')),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.close),
                      label: const Text('Dismiss'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.successGreen,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      onPressed: () async {
                        try {
                          await ref.read(alarmScreenChannelProvider).unlock();
                          await ref.read(waterRepositoryProvider).updateOrderStatus(widget.orderId, OrderStatus.accepted);
                          await ref.read(alarmScreenChannelProvider).showOnLock(false);
                          triggerRefresh(ref);
                          if (context.mounted) context.pop();
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not accept order: $e')),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.check),
                      label: const Text('Accept Order'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
