import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../data/models/enums.dart';
import '../../data/repositories/providers.dart';
import '../../features/accounting/accounting_screen.dart';
import '../../features/admin/master_admin_screen.dart';
import '../../features/auth/auth_screen.dart';
import '../../features/billing/billing_screen.dart';
import '../../features/customers/customer_detail_screen.dart';
import '../../features/customers/customer_form_screen.dart';
import '../../features/customers/customers_screen.dart';
import '../../features/customers/monthly_card_screen.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/deliveries/deliveries_screen.dart';
import '../../features/groups/groups_screen.dart';
import '../../features/inventory/inventory_screen.dart';
import '../../features/maintenance/maintenance_screen.dart';
import '../../features/maps/map_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/orders/order_alarm_screen.dart';
import '../../features/orders/orders_screen.dart';
import '../../features/qr/qr_screen.dart';
import '../../features/reports/reports_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/staff/staff_screen.dart';
import '../../core/constants/app_constants.dart';
import '../../features/subscription/app_blocked_screen.dart';
import '../../features/subscription/subscription_locked_screen.dart';
import '../widgets/main_shell.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final onboardingDone = ref.watch(onboardingDoneProvider);
  final authed = ref.watch(isAuthenticatedProvider);
  final role = ref.watch(userRoleProvider);
  final subActive = ref.watch(subscriptionActiveProvider);
  final blockReason = (authed && role != UserRole.admin)
      ? ref.watch(appConfigProvider).valueOrNull?.blockReasonFor(
            role: role,
            currentVersionCode: AppConstants.appVersionCode,
          )
      : null;

  String initial;
  if (!onboardingDone) {
    initial = '/onboarding';
  } else if (!authed) {
    initial = '/auth';
  } else if (role == UserRole.admin) {
    initial = '/admin';
  } else if (blockReason != null) {
    initial = '/app-blocked?reason=$blockReason';
  } else if (!subActive) {
    initial = '/subscription-locked';
  } else {
    initial = '/dashboard';
  }

  return GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
      GoRoute(path: '/auth', builder: (_, __) => const AuthScreen()),
      GoRoute(path: '/admin', builder: (_, __) => const MasterAdminScreen()),
      GoRoute(
        path: '/app-blocked',
        builder: (_, state) => AppBlockedScreen(reason: state.uri.queryParameters['reason'] ?? 'maintenance'),
      ),
      GoRoute(path: '/subscription-locked', builder: (_, __) => const SubscriptionLockedScreen()),
      GoRoute(path: '/v/:vendorId', builder: (_, __) => const DashboardScreen()),
      GoRoute(path: '/c/:customerId', builder: (_, state) => CustomerDetailScreen(customerId: state.pathParameters['customerId'] ?? '')),
      GoRoute(
        path: '/alarm/:orderId',
        builder: (_, state) => OrderAlarmScreen(orderId: state.pathParameters['orderId'] ?? ''),
      ),
      ShellRoute(
        builder: (_, __, child) => MainShell(child: child),
        routes: [
          GoRoute(path: '/dashboard', builder: (_, __) => const DashboardScreen()),
          GoRoute(path: '/customers', builder: (_, __) => const CustomersScreen()),
          GoRoute(path: '/deliveries', builder: (_, __) => const DeliveriesScreen()),
          GoRoute(path: '/orders', builder: (_, __) => const OrdersScreen()),
          GoRoute(path: '/billing', builder: (_, __) => const BillingScreen()),
        ],
      ),
      GoRoute(path: '/customers/new', builder: (_, __) => const CustomerFormScreen()),
      GoRoute(
        path: '/customers/edit/:id',
        builder: (_, state) => CustomerFormScreen(customerId: state.pathParameters['id']),
      ),
      GoRoute(
        path: '/customers/:id',
        builder: (_, state) => CustomerDetailScreen(customerId: state.pathParameters['id'] ?? ''),
      ),
      GoRoute(
        path: '/customers/:id/card',
        builder: (_, state) => MonthlyCardScreen(customerId: state.pathParameters['id'] ?? ''),
      ),
      GoRoute(path: '/groups', builder: (_, __) => const GroupsScreen()),
      GoRoute(path: '/qr', builder: (_, __) => const QrScreen()),
      GoRoute(path: '/maps', builder: (_, __) => const MapScreen()),
      GoRoute(path: '/inventory', builder: (_, __) => const InventoryScreen()),
      GoRoute(path: '/accounting', builder: (_, __) => const AccountingScreen()),
      GoRoute(path: '/reports', builder: (_, __) => const ReportsScreen()),
      GoRoute(path: '/staff', builder: (_, __) => const StaffScreen()),
      GoRoute(path: '/maintenance', builder: (_, __) => const MaintenanceScreen()),
      GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
    ],
  );
});
