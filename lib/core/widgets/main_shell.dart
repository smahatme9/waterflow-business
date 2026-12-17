import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../data/models/enums.dart';
import '../../data/repositories/providers.dart';

class MainShell extends ConsumerWidget {
  final Widget child;
  const MainShell({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(userRoleProvider);
    final location = GoRouterState.of(context).matchedLocation;

    final List<({String route, NavigationDestination dest})> tabs;
    if (role == UserRole.customer) {
      tabs = const [
        (route: '/dashboard', dest: NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home')),
        (route: '/orders', dest: NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'My Orders')),
        (route: '/billing', dest: NavigationDestination(icon: Icon(Icons.picture_as_pdf_outlined), selectedIcon: Icon(Icons.picture_as_pdf), label: 'My Bills')),
      ];
    } else if (role == UserRole.staff) {
      tabs = const [
        (route: '/dashboard', dest: NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Home')),
        (route: '/deliveries', dest: NavigationDestination(icon: Icon(Icons.local_shipping_outlined), selectedIcon: Icon(Icons.local_shipping), label: 'Deliveries')),
        (route: '/orders', dest: NavigationDestination(icon: Icon(Icons.assignment_outlined), selectedIcon: Icon(Icons.assignment), label: 'Orders')),
      ];
    } else {
      tabs = const [
        (route: '/dashboard', dest: NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Home')),
        (route: '/customers', dest: NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Customers')),
        (route: '/deliveries', dest: NavigationDestination(icon: Icon(Icons.local_shipping_outlined), selectedIcon: Icon(Icons.local_shipping), label: 'Deliveries')),
        (route: '/orders', dest: NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Orders')),
        (route: '/billing', dest: NavigationDestination(icon: Icon(Icons.picture_as_pdf_outlined), selectedIcon: Icon(Icons.picture_as_pdf), label: 'Bills')),
      ];
    }

    var idx = tabs.indexWhere((t) => location.startsWith(t.route));
    if (idx < 0) idx = 0;

    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: idx,
        onDestinationSelected: (i) => context.go(tabs[i].route),
        destinations: tabs.map((t) => t.dest).toList(),
      ),
    );
  }
}
