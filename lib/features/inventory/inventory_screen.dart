import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/enums.dart';
import '../../data/models/product_model.dart';
import '../../data/models/vehicle_load_model.dart';
import '../../data/repositories/providers.dart';

class InventoryScreen extends ConsumerWidget {
  const InventoryScreen({super.key});

  /// Computes net units currently loaded on vehicles per productId from trip logs,
  /// completely separate from `stockInUse` (which only deliveries modify) (BUG-09).
  static Map<String, int> computeStockOnVehicle(List<VehicleLoadModel> loads) {
    final counts = <String, int>{};
    for (final l in loads) {
      final delta = l.isLoad ? l.quantity : -l.quantity;
      counts[l.productId] = (counts[l.productId] ?? 0) + delta;
    }
    return {
      for (final e in counts.entries) e.key: e.value < 0 ? 0 : e.value,
    };
  }

  /// Validates Vendor SKU edits for unitPrice, stockTotal, and stockDamaged (BUG-09).
  static String? validateSkuEdit({
    required double? unitPrice,
    required int? stockTotal,
    required int? stockDamaged,
  }) {
    if (unitPrice == null || unitPrice < 0) {
      return 'Enter a valid non-negative unit price.';
    }
    if (stockTotal == null || stockTotal < 0) {
      return 'Enter a valid non-negative total stock.';
    }
    if (stockDamaged == null || stockDamaged < 0) {
      return 'Enter a valid non-negative damaged count.';
    }
    if (stockDamaged > stockTotal) {
      return 'Damaged stock cannot exceed total stock.';
    }
    return null;
  }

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
    try {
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
                  TextField(
                    controller: qtyCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Quantity'),
                  ),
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
          // BUG-09: Vehicle load/unload is a separate trip log and must NOT modify stockInUse.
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
          triggerRefresh(ref);
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not log vehicle movement: $e')),
            );
          }
        }
      }
    } finally {
      qtyCtrl.dispose();
    }
  }

  Future<void> _editSkuDialog(BuildContext context, WidgetRef ref, ProductModel product) async {
    final priceCtrl = TextEditingController(
      text: product.unitPrice.toStringAsFixed(product.unitPrice == product.unitPrice.roundToDouble() ? 0 : 2),
    );
    final totalCtrl = TextEditingController(text: '${product.stockTotal}');
    final damagedCtrl = TextEditingController(text: '${product.stockDamaged}');
    String? errorText;

    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            title: Text('Edit ${product.name}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: priceCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Unit Price (₹)'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: totalCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Total Stock'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: damagedCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Damaged Stock'),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 8),
                    Text(errorText!, style: const TextStyle(color: AppTheme.dangerRed, fontSize: 12)),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(
                onPressed: () {
                  final err = validateSkuEdit(
                    unitPrice: double.tryParse(priceCtrl.text.trim()),
                    stockTotal: int.tryParse(totalCtrl.text.trim()),
                    stockDamaged: int.tryParse(damagedCtrl.text.trim()),
                  );
                  if (err != null) {
                    setLocal(() => errorText = err);
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );

      if (ok == true) {
        final unitPrice = double.tryParse(priceCtrl.text.trim());
        final stockTotal = int.tryParse(totalCtrl.text.trim());
        final stockDamaged = int.tryParse(damagedCtrl.text.trim());
        if (validateSkuEdit(unitPrice: unitPrice, stockTotal: stockTotal, stockDamaged: stockDamaged) != null) {
          return;
        }
        try {
          await ref.read(waterRepositoryProvider).saveProduct(
                product.copyWith(
                  unitPrice: unitPrice,
                  stockTotal: stockTotal,
                  stockDamaged: stockDamaged,
                ),
              );
          triggerRefresh(ref);
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not update SKU: $e')),
            );
          }
        }
      }
    } finally {
      priceCtrl.dispose();
      totalCtrl.dispose();
      damagedCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(userRoleProvider);
    final products = ref.watch(productsProvider).valueOrNull ?? [];
    final loads = ref.watch(vehicleLoadsProvider).valueOrNull ?? [];
    final onVehicleMap = computeStockOnVehicle(loads);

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
                subtitle: Text(
                  'Total: ${p.stockTotal} • In Use: ${p.stockInUse} • Damaged: ${p.stockDamaged}'
                  '${(onVehicleMap[p.id] ?? 0) > 0 ? ' • On Vehicle: ${onVehicleMap[p.id]}' : ''}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('${p.stockAvailable} avail', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.successGreen)),
                        Text('₹${p.unitPrice.toStringAsFixed(0)}', style: const TextStyle(fontSize: 12)),
                      ],
                    ),
                    if (role == UserRole.vendor)
                      IconButton(
                        tooltip: 'Edit SKU',
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: () => _editSkuDialog(context, ref, p),
                      ),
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
