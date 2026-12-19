import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/services/alarm_screen_channel.dart';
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
  late final AlarmScreenChannel _alarmChannel;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _alarmChannel = ref.read(alarmScreenChannelProvider);
    _alarmChannel.showOnLock(true);
  }

  @override
  void dispose() {
    _alarmChannel.showOnLock(false);
    super.dispose();
  }

  Future<void> _handleAction({
    required OrderStatus targetStatus,
    required bool unlockScreen,
    required String errorPrefix,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final repo = ref.read(waterRepositoryProvider);
      final refreshNotifier = ref.read(dataRefreshProvider.notifier);
      await repo.updateOrderStatus(widget.orderId, targetStatus);
      if (unlockScreen) {
        await _alarmChannel.unlock();
      }
      await _alarmChannel.showOnLock(false);
      if (!mounted) return;

      final router = GoRouter.maybeOf(context);
      if (router != null) {
        if (router.canPop()) {
          router.pop();
        } else {
          router.go('/orders');
        }
      } else {
        Navigator.of(context).maybePop();
      }

      // Trigger provider refresh after this route finishes popping so we never
      // rebuild an element while it is being unmounted (_elements.contains crash).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        refreshNotifier.state++;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('$errorPrefix: $e')),
        );
      }
    }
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
                      onPressed: _busy
                          ? null
                          : () => _handleAction(
                                targetStatus: OrderStatus.cancelled,
                                unlockScreen: false,
                                errorPrefix: 'Could not dismiss order',
                              ),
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
                      onPressed: _busy
                          ? null
                          : () => _handleAction(
                                targetStatus: OrderStatus.accepted,
                                unlockScreen: true,
                                errorPrefix: 'Could not accept order',
                              ),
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
