import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/kpi_card.dart';
import '../../data/models/delivery_model.dart';
import '../../data/models/enums.dart';
import '../../data/models/order_model.dart';
import '../../data/repositories/providers.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  /// Filters today's deliveries and active orders for a specific staff member (BUG-14).
  /// - Deliveries are filtered strictly to `d.staffId == staffRefId`.
  /// - Assigned orders match `o.assignedStaffId == staffRefId` (non-delivered/cancelled).
  /// - Unassigned pending orders have `status == OrderStatus.pending` and blank `assignedStaffId`.
  static ({
    List<DeliveryModel> myDeliveries,
    List<OrderModel> myAssignedOrders,
    List<OrderModel> unassignedPendingOrders,
  }) filterStaffData({
    required List<DeliveryModel> todayDeliveries,
    required List<OrderModel> orders,
    required String staffRefId,
  }) {
    final cleanRefId = staffRefId.trim();
    final myDeliveries = cleanRefId.isEmpty
        ? const <DeliveryModel>[]
        : todayDeliveries.where((d) => d.staffId == cleanRefId).toList();
    final myAssignedOrders = cleanRefId.isEmpty
        ? const <OrderModel>[]
        : orders
            .where(
              (o) =>
                  o.assignedStaffId == cleanRefId &&
                  o.status != OrderStatus.delivered &&
                  o.status != OrderStatus.cancelled,
            )
            .toList();
    final unassignedPendingOrders = orders
        .where(
          (o) =>
              o.status == OrderStatus.pending &&
              o.assignedStaffId.trim().isEmpty,
        )
        .toList();
    return (
      myDeliveries: myDeliveries,
      myAssignedOrders: myAssignedOrders,
      unassignedPendingOrders: unassignedPendingOrders,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(userRoleProvider);
    final refId = ref.watch(currentRefIdProvider);
    final isDemo = ref.watch(demoModeProvider);
    final vendor = ref.watch(vendorProvider).valueOrNull;
    final customers = ref.watch(customersProvider).valueOrNull ?? [];
    final allDeliveries = ref.watch(deliveriesProvider).valueOrNull ?? [];
    final orders = ref.watch(ordersProvider).valueOrNull ?? [];
    final todayKey = AppFormatters.dateKey(DateTime.now());
    final todayDeliveries = allDeliveries.where((d) => d.dateKey == todayKey).toList();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(vendor?.businessName ?? 'WaterFlow Business'),
            Text(
              '${role.label}${isDemo ? ' • Demo Mode' : ''}',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Colors.grey.shade600),
            ),
          ],
        ),
        actions: [
          if (role != UserRole.customer)
            IconButton(
              icon: const Icon(Icons.notifications_active_outlined),
              tooltip: 'Test Order Alarm',
              onPressed: () {
                final pending = orders.where((o) => o.status == OrderStatus.pending).toList();
                final id = pending.isNotEmpty ? pending.first.id : 'ord_1';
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
        child: switch (role) {
          UserRole.customer => _CustomerDashboard(
              customers: customers,
              orders: orders,
              upiId: vendor?.upiId.trim() ?? '',
              businessName: vendor?.businessName ?? 'WaterFlow Business',
            ),
          UserRole.staff => _StaffDashboard(
              todayDeliveries: todayDeliveries,
              orders: orders,
              staffRefId: refId,
            ),
          UserRole.admin || UserRole.vendor => _VendorDashboard(
              customers: customers,
              todayDeliveries: todayDeliveries,
              orders: orders,
            ),
        },
      ),
    );
  }
}

class _VendorDashboard extends StatelessWidget {
  final List<dynamic> customers;
  final List<dynamic> todayDeliveries;
  final List<dynamic> orders;

  const _VendorDashboard({
    required this.customers,
    required this.todayDeliveries,
    required this.orders,
  });

  @override
  Widget build(BuildContext context) {
    final deliveredCount = todayDeliveries.fold<int>(0, (s, d) => s + (d.totalDelivered as int));
    final returnedCount = todayDeliveries.fold<int>(0, (s, d) => s + (d.totalReturned as int));
    final cashToday = todayDeliveries
        .where((d) => d.paymentMode == PaymentMode.cash)
        .fold<double>(0.0, (s, d) => s + (d.amountPaid as double));
    final upiToday = todayDeliveries
        .where((d) => d.paymentMode == PaymentMode.upi)
        .fold<double>(0.0, (s, d) => s + (d.amountPaid as double));
    final pendingOrders = orders.where((o) => o.status == OrderStatus.pending).toList();
    final totalMarketDue = customers.fold<double>(0.0, (s, c) => s + ((c.dueAmount as double) > 0 ? (c.dueAmount as double) : 0.0));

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

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (pendingOrders.isNotEmpty)
          Card(
            color: AppTheme.warningAmber.withOpacity(0.12),
            child: ListTile(
              leading: const Icon(Icons.alarm, color: AppTheme.warningAmber),
              title: Text('${pendingOrders.length} pending order(s) waiting'),
              subtitle: Text('Latest: ${pendingOrders.first.customerName} • ${pendingOrders.first.quantity}x ${pendingOrders.first.productName}'),
              trailing: TextButton(onPressed: () => context.go('/orders'), child: const Text('View')),
            ),
          ),
        const SizedBox(height: 12),
        Text("Today's Overview", style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        GridView(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisExtent: 126,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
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
        GridView(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisExtent: 86,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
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
                    Text(a.label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _StaffDashboard extends StatelessWidget {
  final List<DeliveryModel> todayDeliveries;
  final List<OrderModel> orders;
  final String staffRefId;

  const _StaffDashboard({
    required this.todayDeliveries,
    required this.orders,
    required this.staffRefId,
  });

  @override
  Widget build(BuildContext context) {
    final scoped = DashboardScreen.filterStaffData(
      todayDeliveries: todayDeliveries,
      orders: orders,
      staffRefId: staffRefId,
    );
    final myDeliveries = scoped.myDeliveries;
    final myAssignedOrders = scoped.myAssignedOrders;
    final unassignedPending = scoped.unassignedPendingOrders;

    final deliveredCount = myDeliveries.fold<int>(0, (s, d) => s + d.totalDelivered);
    final returnedCount = myDeliveries.fold<int>(0, (s, d) => s + d.totalReturned);

    final actions = [
      (label: 'QR Scan', icon: Icons.qr_code_scanner, route: '/qr', color: Colors.teal),
      (label: 'Route Map', icon: Icons.map, route: '/maps', color: Colors.green),
      (label: 'Load/Unload', icon: Icons.inventory_2, route: '/inventory', color: Colors.orange),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('My Route Today', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        GridView(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisExtent: 126,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            KpiCard(label: 'Trips Today', value: '${myDeliveries.length}', icon: Icons.local_shipping, color: AppTheme.primaryBlue, onTap: () => context.go('/deliveries')),
            KpiCard(label: 'Jars Delivered', value: '$deliveredCount', icon: Icons.arrow_upward, color: AppTheme.successGreen),
            KpiCard(label: 'Empty Collected', value: '$returnedCount', icon: Icons.arrow_downward, color: Colors.teal),
            KpiCard(label: 'My Assigned Orders', value: '${myAssignedOrders.length}', icon: Icons.assignment, color: AppTheme.warningAmber, onTap: () => context.go('/orders')),
          ],
        ),
        const SizedBox(height: 20),
        Text('Field Tools', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        GridView(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisExtent: 96,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: actions.map((a) {
            return Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => context.push(a.route),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(a.icon, color: a.color, size: 28),
                    const SizedBox(height: 8),
                    Text(a.label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
        if (myAssignedOrders.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Assigned to Me', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          for (final o in myAssignedOrders)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.assignment_ind, color: AppTheme.primaryBlue),
                title: Text('${o.customerName} • ${o.quantity}x ${o.productName}', style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(o.status.label),
                trailing: TextButton(onPressed: () => context.go('/orders'), child: const Text('Open')),
              ),
            ),
        ],
        if (unassignedPending.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Unassigned Pending Orders', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          for (final o in unassignedPending)
            Card(
              color: AppTheme.warningAmber.withOpacity(0.10),
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.pending_actions, color: AppTheme.warningAmber),
                title: Text('${o.customerName} • ${o.quantity}x ${o.productName}', style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Unassigned • Waiting for pickup'),
                trailing: TextButton(onPressed: () => context.go('/orders'), child: const Text('View')),
              ),
            ),
        ],
      ],
    );
  }
}

class _CustomerDashboard extends ConsumerWidget {
  final List<dynamic> customers;
  final List<dynamic> orders;
  final String upiId;
  final String businessName;

  const _CustomerDashboard({
    required this.customers,
    required this.orders,
    required this.upiId,
    required this.businessName,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final refId = ref.watch(currentRefIdProvider);
    final me = refId.isNotEmpty
        ? customers.where((c) => c.id == refId).firstOrNull
        : (customers.isNotEmpty ? customers.first : null);
    final myOrders = me == null ? [] : orders.where((o) => o.customerId == me.id).toList();
    final jarsInUse = me != null ? (me.totalJarsInUse as int) : 0;
    final dueAmount = me != null ? (me.dueAmount as double) : 0.0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: AppTheme.primaryBlue.withOpacity(0.08),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  me != null ? 'Welcome, ${me.name}' : 'Welcome to $businessName',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(me?.address ?? 'Customer Account', style: TextStyle(color: Colors.grey.shade700)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        GridView(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisExtent: 126,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            KpiCard(label: 'My Jars in Use', value: '$jarsInUse', icon: Icons.water_drop, color: AppTheme.primaryBlue),
            KpiCard(
              label: dueAmount < 0 ? 'Advance Credit' : 'My Due Amount',
              value: AppFormatters.currency(dueAmount.abs()),
              icon: Icons.currency_rupee,
              color: dueAmount > 0 ? AppTheme.dangerRed : AppTheme.successGreen,
            ),
            KpiCard(label: 'My Orders', value: '${myOrders.length}', icon: Icons.receipt_long, color: AppTheme.warningAmber, onTap: () => context.go('/orders')),
            KpiCard(label: 'My Bills', value: 'View PDF', icon: Icons.picture_as_pdf, color: Colors.indigo, onTap: () => context.go('/billing')),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => context.go('/orders'),
          icon: const Icon(Icons.add_shopping_cart),
          label: const Text('Place New Water Order'),
        ),
        const SizedBox(height: 10),
        if (me != null)
          OutlinedButton.icon(
            onPressed: () => context.push('/customers/${me.id}/card'),
            icon: const Icon(Icons.calendar_month),
            label: const Text('View Monthly Delivery Card'),
          ),
        if (dueAmount > 0 && me != null && upiId.trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () {
              ref.read(paymentAdapterProvider).initiatePayment(
                    orderId: 'due_${me.id}',
                    amount: dueAmount,
                    payeeUpiId: upiId,
                    payeeName: businessName,
                    customerPhone: me.phone as String,
                  );
            },
            icon: const Icon(Icons.payments_outlined),
            label: Text('Pay Due via UPI (${AppFormatters.currency(dueAmount)})'),
          ),
        ],
      ],
    );
  }
}
