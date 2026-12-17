import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/kpi_card.dart';
import '../../data/models/enums.dart';
import '../../data/repositories/providers.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(userRoleProvider);
    final isDemo = ref.watch(demoModeProvider);
    final vendorAsync = ref.watch(vendorProvider);
    final customersAsync = ref.watch(customersProvider);
    final deliveriesAsync = ref.watch(deliveriesProvider);
    final ordersAsync = ref.watch(ordersProvider);
    final todayKey = AppFormatters.dateKey(DateTime.now());

    final customers = customersAsync.valueOrNull ?? [];
    final allDeliveries = deliveriesAsync.valueOrNull ?? [];
    final todayDeliveries = allDeliveries.where((d) => d.dateKey == todayKey).toList();
    final orders = ordersAsync.valueOrNull ?? [];

    final deliveredCount = todayDeliveries.fold<int>(0, (s, d) => s + d.totalDelivered);
    final returnedCount = todayDeliveries.fold<int>(0, (s, d) => s + d.totalReturned);
    final cashToday = todayDeliveries
        .where((d) => d.paymentMode == PaymentMode.cash)
        .fold<double>(0.0, (s, d) => s + d.amountPaid);
    final upiToday = todayDeliveries
        .where((d) => d.paymentMode == PaymentMode.upi)
        .fold<double>(0.0, (s, d) => s + d.amountPaid);
    final pendingOrders = orders.where((o) => o.status == OrderStatus.pending).toList();
    final totalMarketDue = customers.fold<double>(0.0, (s, c) => s + c.dueAmount);

    final quickActions = [
      (label: 'Groups', icon: Icons.groups, route: '/groups', color: Colors.indigo),
      (label: 'QR Scan', icon: Icons.qr_code_scanner, route: '/qr', color: Colors.teal),
      (label: 'Live Map', icon: Icons.map, route: '/maps', color: Colors.green),
      (label: 'Inventory', icon: Icons.inventory_2, route: '/inventory', color: Colors.orange),
      (label: 'Accounting', icon: Icons.account_balance_wallet, route: '/accounting', color: Colors.purple),
      (label: 'Reports', icon: Icons.bar_chart, route: '/reports', color: AppTheme.primaryBlue),
      (label: 'Staff', icon: Icons.badge, route: '/staff', color: Colors.brown),
      (label: 'Maintenance', icon: Icons.build, route: '/maintenance', color: Colors.blueGrey),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(vendorAsync.valueOrNull?.businessName ?? 'WaterFlow Business'),
            Text(
              '${role.label}${isDemo ? ' • Demo Mode' : ''}',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Colors.grey.shade600),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_active_outlined),
            tooltip: 'Test Order Alarm',
            onPressed: () {
              final id = pendingOrders.isNotEmpty ? pendingOrders.first.id : 'ord_1';
              context.push('/alarm/$id');
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => triggerRefresh(ref),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (pendingOrders.isNotEmpty)
              Card(
                color: AppTheme.warningAmber.withOpacity(0.12),
                child: ListTile(
                  leading: const Icon(Icons.alarm, color: AppTheme.warningAmber),
                  title: Text('${pendingOrders.length} pending order(s) waiting'),
                  subtitle: Text('Latest: ${pendingOrders.first.customerName} • ${pendingOrders.first.quantity}x ${pendingOrders.first.productName}'),
                  trailing: TextButton(
                    onPressed: () => context.go('/orders'),
                    child: const Text('View'),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Text("Today's Overview", style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.35,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              children: [
                KpiCard(label: 'Deliveries Today', value: '${todayDeliveries.length}', icon: Icons.local_shipping, color: AppTheme.primaryBlue, onTap: () => context.go('/deliveries')),
                KpiCard(label: 'Jars Delivered', value: '$deliveredCount', icon: Icons.arrow_upward, color: AppTheme.successGreen),
                KpiCard(label: 'Empty Returned', value: '$returnedCount', icon: Icons.arrow_downward, color: Colors.teal),
                KpiCard(label: 'Cash / UPI Today', value: '${AppFormatters.currency(cashToday)} / ${AppFormatters.currency(upiToday)}', icon: Icons.currency_rupee, color: Colors.indigo),
                KpiCard(label: 'Pending Orders', value: '${pendingOrders.length}', icon: Icons.pending_actions, color: AppTheme.warningAmber, onTap: () => context.go('/orders')),
                KpiCard(label: 'Total Market Due', value: AppFormatters.currency(totalMarketDue), icon: Icons.account_balance, color: AppTheme.dangerRed, onTap: () => context.go('/customers')),
              ],
            ),
            const SizedBox(height: 20),
            Text('Modules', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              children: quickActions.map((a) {
                return Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => context.push(a.route),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(a.icon, color: a.color, size: 24),
                        const SizedBox(height: 6),
                        Text(
                          a.label,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}
