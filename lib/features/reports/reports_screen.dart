import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/repositories/providers.dart';

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deliveries = ref.watch(deliveriesProvider).valueOrNull ?? [];
    final customers = ref.watch(customersProvider).valueOrNull ?? [];

    final totalRevenue = deliveries.fold<double>(0, (s, d) => s + d.billTotal);
    final totalCollected = deliveries.fold<double>(0, (s, d) => s + d.amountPaid);
    final totalDue = customers.fold<double>(0, (s, c) => s + c.dueAmount);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports & Exports'),
        actions: [
          IconButton(
            tooltip: 'Export Deliveries CSV',
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: () async {
              try {
                final file = await ref.read(csvExportServiceProvider).exportDeliveries(deliveries);
                await Share.shareXFiles([XFile(file.path)], text: 'WaterFlow Deliveries CSV');
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Export failed: $e')),
                  );
                }
              }
            },
          ),
          IconButton(
            tooltip: 'Export Customers CSV',
            icon: const Icon(Icons.download),
            onPressed: () async {
              try {
                final file = await ref.read(csvExportServiceProvider).exportCustomers(customers);
                await Share.shareXFiles([XFile(file.path)], text: 'WaterFlow Customers CSV');
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Export failed: $e')),
                  );
                }
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Collection vs Market Due', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 210,
                    child: BarChart(
                      BarChartData(
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              getTitlesWidget: (v, _) => Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(['Billed', 'Collected', 'Due'][v.toInt().clamp(0, 2)]),
                              ),
                            ),
                          ),
                        ),
                        barGroups: [
                          BarChartGroupData(x: 0, barRods: [BarChartRodData(toY: totalRevenue, width: 28, color: AppTheme.primaryBlue)]),
                          BarChartGroupData(x: 1, barRods: [BarChartRodData(toY: totalCollected, width: 28, color: AppTheme.successGreen)]),
                          BarChartGroupData(x: 2, barRods: [BarChartRodData(toY: totalDue, width: 28, color: AppTheme.dangerRed)]),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              title: const Text('Total Billed'),
              trailing: Text(AppFormatters.currency(totalRevenue), style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
          Card(
            child: ListTile(
              title: const Text('Total Collected'),
              trailing: Text(AppFormatters.currency(totalCollected), style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.successGreen)),
            ),
          ),
          Card(
            child: ListTile(
              title: const Text('Market Due'),
              trailing: Text(AppFormatters.currency(totalDue), style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.dangerRed)),
            ),
          ),
        ],
      ),
    );
  }
}
