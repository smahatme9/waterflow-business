import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/utils/balance_calculator.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/delivery_model.dart';
import '../../data/models/enums.dart';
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
  PaymentMode _mode = PaymentMode.cash;
  final _paidCtrl = TextEditingController();

  @override
  void dispose() {
    _paidCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider).valueOrNull ?? [];
    final product = products.where((p) => p.id == _productId).firstOrNull ?? (products.isNotEmpty ? products.first : null);
    final rate = product != null
        ? BalanceCalculator.effectiveRate(customer: widget.customer, product: product)
        : 30.0;
    final total = _delivered * rate;
    final paidAmount = _mode == PaymentMode.credit
        ? 0.0
        : (double.tryParse(_paidCtrl.text.trim()) ?? total);

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Record Delivery — ${widget.customer.name}', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            if (products.isNotEmpty)
              DropdownButtonFormField<String>(
                value: product?.id,
                decoration: const InputDecoration(labelText: 'Product SKU'),
                items: products.map((p) => DropdownMenuItem(value: p.id, child: Text('${p.name} (₹${p.unitPrice.toStringAsFixed(0)})'))).toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _productId = v);
                },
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
                ButtonSegment(value: PaymentMode.cash, label: Text('Cash')),
                ButtonSegment(value: PaymentMode.upi, label: Text('UPI')),
                ButtonSegment(value: PaymentMode.credit, label: Text('Credit')),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
            const SizedBox(height: 12),
            if (_mode != PaymentMode.credit)
              TextField(
                controller: _paidCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Amount Paid (default ${AppFormatters.currency(total)})',
                ),
              ),
            const SizedBox(height: 12),
            Text(
              'Bill Total: ${AppFormatters.currency(total)}  •  New Due Delta: ${AppFormatters.currency(total - paidAmount)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: product == null
                  ? null
                  : () async {
                      final now = DateTime.now();
                      final delivery = DeliveryModel(
                        id: 'del_${now.millisecondsSinceEpoch}',
                        customerId: widget.customer.id,
                        customerName: widget.customer.name,
                        staffId: ref.read(userRoleProvider).key,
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
                        paymentMode: _mode,
                        lat: widget.customer.lat,
                        lng: widget.customer.lng,
                        timestamp: now.millisecondsSinceEpoch,
                      );
                      await ref.read(waterRepositoryProvider).recordDelivery(delivery);
                      triggerRefresh(ref);
                      if (context.mounted) Navigator.pop(context);
                    },
              icon: const Icon(Icons.check),
              label: const Text('Save Entry'),
            ),
          ],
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
              Text('$value', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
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
