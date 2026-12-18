import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/enums.dart';
import '../../data/models/product_model.dart';
import '../../data/models/staff_model.dart';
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

  /// Validates Vendor SKU edits for unitPrice, stockTotal, stockInUse, and
  /// stockDamaged (BUG-09, BUG-E0-2).
  static String? validateSkuEdit({
    required double? unitPrice,
    required int? stockTotal,
    required int? stockInUse,
    required int? stockDamaged,
  }) {
    if (unitPrice == null || unitPrice < 0) {
      return 'Enter a valid non-negative unit price.';
    }
    if (stockTotal == null || stockTotal < 0) {
      return 'Enter a valid non-negative total stock.';
    }
    if (stockInUse == null || stockInUse < 0) {
      return 'Enter a valid non-negative in-use count.';
    }
    if (stockDamaged == null || stockDamaged < 0) {
      return 'Enter a valid non-negative damaged count.';
    }
    if (stockDamaged > stockTotal) {
      return 'Damaged stock cannot exceed total stock.';
    }
    if (stockInUse + stockDamaged > stockTotal) {
      return 'In Use + Damaged stock cannot exceed total stock.';
    }
    return null;
  }

  Future<void> _logVehicleMovement(BuildContext context, WidgetRef ref, {required bool isLoad}) async {
    final List<ProductModel> products;
    final cachedProducts = ref.read(productsProvider).valueOrNull;
    if (cachedProducts != null) {
      products = cachedProducts;
    } else {
      products = await ref.read(productsProvider.future);
    }
    final List<StaffModel> staff;
    final cachedStaff = ref.read(staffProvider).valueOrNull;
    if (cachedStaff != null) {
      staff = cachedStaff;
    } else {
      staff = await ref.read(staffProvider.future);
    }
    if (!context.mounted) return;
    if (products.isEmpty || staff.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Add at least one delivery staff member first.')),
        );
      }
      return;
    }

    final result = await showDialog<_VehicleMovementResult>(
      context: context,
      builder: (_) => _VehicleMovementDialog(
        isLoad: isLoad,
        products: products,
        staff: staff,
      ),
    );
    if (result == null || !context.mounted) return;
    if (result.quantity <= 0) return;

    try {
      // BUG-09: Vehicle load/unload is a separate trip log and must NOT modify stockInUse.
      final repo = ref.read(waterRepositoryProvider);
      await repo.saveVehicleLoad(
        VehicleLoadModel(
          id: 'vl_${DateTime.now().millisecondsSinceEpoch}',
          staffId: result.staff.id,
          staffName: result.staff.name,
          productId: result.product.id,
          productName: result.product.name,
          quantity: result.quantity,
          isLoad: isLoad,
          timestamp: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      if (context.mounted) triggerRefresh(ref);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not log vehicle movement: $e')),
        );
      }
    }
  }

  Future<void> _editSkuDialog(BuildContext context, WidgetRef ref, ProductModel product) async {
    final result = await showDialog<_SkuEditResult>(
      context: context,
      builder: (_) => _EditSkuDialog(product: product),
    );
    if (result == null || !context.mounted) return;

    try {
      await ref.read(waterRepositoryProvider).updateProductFields(
            product.id,
            unitPrice: result.unitPrice,
            stockTotal: result.stockTotal,
            stockDamaged: result.stockDamaged,
            stockInUse: result.stockInUse != product.stockInUse ? result.stockInUse : null,
          );
      if (context.mounted) triggerRefresh(ref);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.dangerRed, content: Text('Could not update SKU: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(userRoleProvider);
    final products = ref.watch(productsProvider).valueOrNull ?? [];
    final loads = ref.watch(vehicleLoadsProvider).valueOrNull ?? [];
    ref.watch(staffProvider);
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

class _VehicleMovementResult {
  final StaffModel staff;
  final ProductModel product;
  final int quantity;
  const _VehicleMovementResult({
    required this.staff,
    required this.product,
    required this.quantity,
  });
}

class _VehicleMovementDialog extends StatefulWidget {
  final bool isLoad;
  final List<ProductModel> products;
  final List<StaffModel> staff;
  const _VehicleMovementDialog({
    required this.isLoad,
    required this.products,
    required this.staff,
  });

  @override
  State<_VehicleMovementDialog> createState() => _VehicleMovementDialogState();
}

class _VehicleMovementDialogState extends State<_VehicleMovementDialog> {
  late StaffModel _member;
  late ProductModel _product;
  late final TextEditingController _qtyCtrl;

  @override
  void initState() {
    super.initState();
    _member = widget.staff.first;
    _product = widget.products.first;
    _qtyCtrl = TextEditingController(text: '20');
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.isLoad ? 'Load Vehicle (Morning)' : 'Unload Vehicle (Evening)'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<StaffModel>(
              isExpanded: true,
              value: _member,
              decoration: const InputDecoration(labelText: 'Staff'),
              items: widget.staff
                  .map((s) => DropdownMenuItem(
                        value: s,
                        child: Text(s.name, overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _member = v);
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<ProductModel>(
              isExpanded: true,
              value: _product,
              decoration: const InputDecoration(labelText: 'SKU'),
              items: widget.products
                  .map((p) => DropdownMenuItem(
                        value: p,
                        child: Text(p.name, overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _product = v);
              },
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _qtyCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Quantity'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
            Navigator.pop(
              context,
              _VehicleMovementResult(staff: _member, product: _product, quantity: qty),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _SkuEditResult {
  final double unitPrice;
  final int stockTotal;
  final int stockInUse;
  final int stockDamaged;
  const _SkuEditResult({
    required this.unitPrice,
    required this.stockTotal,
    required this.stockInUse,
    required this.stockDamaged,
  });
}

class _EditSkuDialog extends StatefulWidget {
  final ProductModel product;
  const _EditSkuDialog({required this.product});

  @override
  State<_EditSkuDialog> createState() => _EditSkuDialogState();
}

class _EditSkuDialogState extends State<_EditSkuDialog> {
  late final TextEditingController _priceCtrl;
  late final TextEditingController _totalCtrl;
  late final TextEditingController _inUseCtrl;
  late final TextEditingController _damagedCtrl;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _priceCtrl = TextEditingController(
      text: p.unitPrice.toStringAsFixed(p.unitPrice == p.unitPrice.roundToDouble() ? 0 : 2),
    );
    _totalCtrl = TextEditingController(text: '${p.stockTotal}');
    _inUseCtrl = TextEditingController(text: '${p.stockInUse}');
    _damagedCtrl = TextEditingController(text: '${p.stockDamaged}');
  }

  @override
  void dispose() {
    _priceCtrl.dispose();
    _totalCtrl.dispose();
    _inUseCtrl.dispose();
    _damagedCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final unitPrice = double.tryParse(_priceCtrl.text.trim());
    final stockTotal = int.tryParse(_totalCtrl.text.trim());
    final stockInUse = int.tryParse(_inUseCtrl.text.trim());
    final stockDamaged = int.tryParse(_damagedCtrl.text.trim());
    final err = InventoryScreen.validateSkuEdit(
      unitPrice: unitPrice,
      stockTotal: stockTotal,
      stockInUse: stockInUse,
      stockDamaged: stockDamaged,
    );
    if (err != null) {
      setState(() => _errorText = err);
      return;
    }
    Navigator.pop(
      context,
      _SkuEditResult(
        unitPrice: unitPrice!,
        stockTotal: stockTotal!,
        stockInUse: stockInUse!,
        stockDamaged: stockDamaged!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Edit ${widget.product.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _priceCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Unit Price (₹)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _totalCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Total Stock'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _inUseCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'In Use'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _damagedCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Damaged Stock'),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              Text(_errorText!, style: const TextStyle(color: AppTheme.dangerRed, fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}
