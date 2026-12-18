import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/vehicle_load_model.dart';
import '../../data/repositories/providers.dart';

class InventoryScreen extends ConsumerWidget {
  const InventoryScreen({super.key});

  Future<void> _logVehicleMovement(BuildContext context, WidgetRef ref, {required bool isLoad}) async {
    final products = ref.read(productsProvider).valueOrNull ?? [];
    final staff = ref.read(staffProvider).valueOrNull ?? [];
    if (products.isEmpty || staff.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Add at least one delivery staff member first.')),
        );
      }
      return;
    }

    var prod = products.first;
    var member = staff.first;
    final qtyCtrl = TextEditingController(text: '20');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(isLoad ? 'Load Vehicle (Morning)' : 'Unload Vehicle (Evening)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField(
                  isExpanded: true,
                  value: member,
                  decoration: const InputDecoration(labelText: 'Staff'),
                  items: staff
                      .map((s) => DropdownMenuItem(
                            value: s,
                            child: Text(s.name, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => member = v);
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField(
                  isExpanded: true,
                  value: prod,
                  decoration: const InputDecoration(labelText: 'SKU'),
                  items: products
                      .map((p) => DropdownMenuItem(
                            value: p,
                            child: Text(p.name, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => prod = v);
                  },
                ),
                const SizedBox(height: 8),
                TextField(controller: qtyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quantity')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok == true) {
      final qty = int.tryParse(qtyCtrl.text.trim()) ?? 0;
      if (qty <= 0) return;
      try {
        final repo = ref.read(waterRepositoryProvider);
        await repo.saveVehicleLoad(
          VehicleLoadModel(
            id: 'vl_${DateTime.now().millisecondsSinceEpoch}',
            staffId: member.id,
            staffName: member.name,
            productId: prod.id,
            productName: prod.name,
            quantity: qty,
            isLoad: isLoad,
            timestamp: DateTime.now().millisecondsSinceEpoch,
          ),
        );
        final delta = isLoad ? qty : -qty;
        final maxInUse = (prod.stockTotal - prod.stockDamaged).clamp(0, prod.stockTotal);
        final nextInUse = (prod.stockInUse + delta).clamp(0, maxInUse);
        await repo.saveProduct(prod.copyWith(stockInUse: nextInUse));
        triggerRefresh(ref);
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not update inventory: $e')),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(productsProvider).valueOrNull ?? [];
    final loads = ref.watch(vehicleLoadsProvider).valueOrNull ?? [];

    return Scaffold(
      appBar: AppBar(title: const Text('Inventory & Vehicle Load')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _logVehicleMovement(context, ref, isLoad: true),
                  icon: const Icon(Icons.upload),
                  label: const Text('Load Vehicle'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _logVehicleMovement(context, ref, isLoad: false),
                  icon: const Icon(Icons.download),
                  label: const Text('Unload Vehicle'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('6 Product SKUs', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          for (final p in products)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.water_drop)),
                title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('Total: ${p.stockTotal} • In Use: ${p.stockInUse} • Damaged: ${p.stockDamaged}'),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('${p.stockAvailable} avail', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.successGreen)),
                    Text('₹${p.unitPrice.toStringAsFixed(0)}', style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          Text('Recent Load / Unload Logs', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          for (final l in loads)
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                leading: Icon(l.isLoad ? Icons.arrow_upward : Icons.arrow_downward, color: l.isLoad ? AppTheme.primaryBlue : Colors.orange),
                title: Text('${l.isLoad ? 'Loaded' : 'Unloaded'} ${l.quantity}x ${l.productName}'),
                subtitle: Text(l.staffName),
              ),
            ),
        ],
      ),
    );
  }
}
