import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/providers.dart';

class MonthlyCardScreen extends ConsumerWidget {
  final String customerId;
  const MonthlyCardScreen({super.key, required this.customerId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final daysInMonth = DateUtils.getDaysInMonth(now.year, now.month);
    final customer = (ref.watch(customersProvider).valueOrNull ?? [])
        .where((c) => c.id == customerId)
        .firstOrNull;
    final deliveries = (ref.watch(deliveriesProvider).valueOrNull ?? [])
        .where((d) => d.customerId == customerId)
        .toList();

    final deliveredByDay = <int, int>{};
    final returnedByDay = <int, int>{};
    for (final d in deliveries) {
      final parsed = DateTime.tryParse(d.dateKey);
      if (parsed != null && parsed.year == now.year && parsed.month == now.month) {
        deliveredByDay[parsed.day] = (deliveredByDay[parsed.day] ?? 0) + d.totalDelivered;
        returnedByDay[parsed.day] = (returnedByDay[parsed.day] ?? 0) + d.totalReturned;
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text('${customer?.name ?? 'Customer'} — Monthly Card')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: GridView.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 5,
            crossAxisSpacing: 6,
            mainAxisSpacing: 6,
            mainAxisExtent: 84,
          ),
          itemCount: daysInMonth,
          itemBuilder: (_, idx) {
            final day = idx + 1;
            final del = deliveredByDay[day] ?? 0;
            final ret = returnedByDay[day] ?? 0;
            final hasEntry = del > 0 || ret > 0;
            return Card(
              margin: EdgeInsets.zero,
              color: hasEntry ? AppTheme.primaryBlue.withOpacity(0.1) : Colors.white,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('$day', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      const SizedBox(height: 2),
                      Text('+$del', style: const TextStyle(fontSize: 11, color: AppTheme.successGreen)),
                      Text('-$ret', style: const TextStyle(fontSize: 11, color: AppTheme.dangerRed)),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
