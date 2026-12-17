import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/balance_calculator.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/delivery_model.dart';
import '../../data/models/enums.dart';
import '../../data/models/product_model.dart';
import '../../data/repositories/providers.dart';

class QuickDeliverySheet extends ConsumerStatefulWidget {
  final CustomerModel customer;
  const QuickDeliverySheet({super.key, required this.customer});

  @override
  ConsumerState<QuickDeliverySheet> createState() => _QuickDeliverySheetState();
}

class _QuickDeliverySheetState extends ConsumerState<QuickDeliverySheet> {
  String _productId = 'jar_20l';
  int _delivered = 1;
  int _returned = 1;
  PaymentMode _mode = PaymentMode.credit;
  final _rateCtrl = TextEditingController();
  final _paidCtrl = TextEditingController(text: '0');
  bool _rateInitialized = false;
  bool _saving = false;

  @override
  void dispose() {
    _rateCtrl.dispose();
    _paidCtrl.dispose();
    super.dispose();
  }

  void _syncRateForProduct(ProductModel product) {
    final effective = BalanceCalculator.effectiveRate(
      customer: widget.customer,
      product: product,
    );
    _rateCtrl.text = effective.toStringAsFixed(effective % 1 == 0 ? 0 : 2);
    _rateInitialized = true;
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider).valueOrNull ?? [];
    final product = products.where((p) => p.id == _productId).firstOrNull ??
        (products.isNotEmpty ? products.first : null);

    if (product != null && !_rateInitialized) {
      _syncRateForProduct(product);
    }

    final defaultRate = product != null
        ? BalanceCalculator.effectiveRate(customer: widget.customer, product: product)
        : 30.0;
    final parsedRate = double.tryParse(_rateCtrl.text.trim());
    final rate = (parsedRate != null && parsedRate >= 0) ? parsedRate : defaultRate;
    final total = _delivered * rate;

    final parsedPaid = double.tryParse(_paidCtrl.text.trim()) ?? 0.0;
    final paidAmount = parsedPaid > 0 ? parsedPaid : 0.0;

    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, bottomInset + bottomPadding + 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Record Delivery — ${widget.customer.name}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              if (products.isNotEmpty)
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: product?.id,
                  decoration: const InputDecoration(labelText: 'Product SKU'),
                  items: products
                      .map((p) => DropdownMenuItem(
                            value: p.id,
                            child: Text(
                              '${p.name} (₹${p.unitPrice.toStringAsFixed(0)})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    final next = products.where((p) => p.id == v).firstOrNull;
                    setState(() {
                      _productId = v;
                      if (next != null) _syncRateForProduct(next);
                    });
                  },
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _rateCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Rate (₹)',
                  helperText: widget.customer.customRates.containsKey(product?.id)
                      ? 'Customer custom rate applied (editable)'
                      : 'Default SKU rate applied (editable)',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _CounterBox(
                      label: 'Give (Delivered)',
                      value: _delivered,
                      onChanged: (v) => setState(() => _delivered = v),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _CounterBox(
                      label: 'Take (Empty Return)',
                      value: _returned,
                      onChanged: (v) => setState(() => _returned = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SegmentedButton<PaymentMode>(
                segments: const [
                  ButtonSegment(value: PaymentMode.credit, label: Text('Credit')),
                  ButtonSegment(value: PaymentMode.cash, label: Text('Cash')),
                  ButtonSegment(value: PaymentMode.upi, label: Text('UPI')),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _paidCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Amount Paid (optional, default ₹0)',
                  prefixText: '₹ ',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              Text(
                'Bill Total: ${AppFormatters.currency(total)}  •  New Due Delta: ${AppFormatters.currency(total - paidAmount)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: (product == null || _saving)
                    ? null
                    : () async {
                        setState(() => _saving = true);
                        try {
                          final now = DateTime.now();
                          final effectiveMode = paidAmount > 0 && _mode == PaymentMode.credit
                              ? PaymentMode.cash
                              : _mode;
                          final delivery = DeliveryModel(
                            id: 'del_${now.millisecondsSinceEpoch}',
                            customerId: widget.customer.id,
                            customerName: widget.customer.name,
                            staffId: ref.read(activeRefIdProvider).isNotEmpty
                                ? ref.read(activeRefIdProvider)
                                : ref.read(userRoleProvider).key,
                            dateKey: AppFormatters.dateKey(now),
                            items: [
                              DeliveryItem(
                                productId: product.id,
                                productName: product.name,
                                delivered: _delivered,
                                emptyReturned: _returned,
                                rate: rate,
                              ),
                            ],
                            amountPaid: paidAmount,
                            paymentMode: effectiveMode,
                            lat: widget.customer.lat,
                            lng: widget.customer.lng,
                            timestamp: now.millisecondsSinceEpoch,
                          );
                          await ref
                              .read(waterRepositoryProvider)
                              .recordDelivery(delivery)
                              .timeout(const Duration(seconds: 12));
                          triggerRefresh(ref);
                          if (context.mounted) Navigator.pop(context);
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                backgroundColor: AppTheme.dangerRed,
                                content: Text('Could not save delivery: $e'),
                              ),
                            );
                          }
                        } finally {
                          if (mounted) setState(() => _saving = false);
                        }
                      },
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check),
                label: Text(_saving ? 'Saving...' : 'Save Entry'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CounterBox extends StatelessWidget {
  final String label;
  final int value;
  final ValueChanged<int> onChanged;
  const _CounterBox({required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(label, style: const TextStyle(fontSize: 12)),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                onPressed: value > 0 ? () => onChanged(value - 1) : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('$value', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              IconButton(
                onPressed: () => onChanged(value + 1),
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
