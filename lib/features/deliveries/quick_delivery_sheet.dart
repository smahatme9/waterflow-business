import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/balance_calculator.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/delivery_model.dart';
import '../../data/models/enums.dart';
import '../../data/repositories/providers.dart';

class QuickDeliverySheet extends ConsumerStatefulWidget {
  final CustomerModel customer;
  final String? initialProductId;
  final int? initialDelivered;
  final int? initialReturned;

  const QuickDeliverySheet({
    super.key,
    required this.customer,
    this.initialProductId,
    this.initialDelivered,
    this.initialReturned,
  });

  /// Validation helper for Save button state (BUG-18).
  static bool canSave({
    required bool hasProduct,
    required bool saving,
    required int delivered,
    required int returned,
    required double? rate,
    required double? paidAmount,
  }) {
    if (!hasProduct || saving) return false;
    if (rate == null || rate < 0) return false;
    if (paidAmount == null || paidAmount < 0) return false;
    if (delivered == 0 && returned == 0 && paidAmount <= 0) return false;
    return true;
  }

  @override
  ConsumerState<QuickDeliverySheet> createState() => _QuickDeliverySheetState();
}

class _QuickDeliverySheetState extends ConsumerState<QuickDeliverySheet> {
  late String _productId;
  late int _delivered;
  late int _returned;
  PaymentMode _mode = PaymentMode.credit;
  final _rateCtrl = TextEditingController();
  final _paidCtrl = TextEditingController(text: '0');
  bool _rateInitialized = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _productId = (widget.initialProductId != null && widget.initialProductId!.trim().isNotEmpty)
        ? widget.initialProductId!
        : 'jar_20l';
    _delivered = (widget.initialDelivered != null && widget.initialDelivered! >= 0)
        ? widget.initialDelivered!
        : 1;
    _returned = (widget.initialReturned != null && widget.initialReturned! >= 0)
        ? widget.initialReturned!
        : 1;
  }

  @override
  void dispose() {
    _rateCtrl.dispose();
    _paidCtrl.dispose();
    super.dispose();
  }

  void _syncRate(double effectiveRate) {
    _rateCtrl.text = effectiveRate.toStringAsFixed(effectiveRate == effectiveRate.roundToDouble() ? 0 : 2);
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider).valueOrNull ?? [];
    final product = products.where((p) => p.id == _productId).firstOrNull ?? (products.isNotEmpty ? products.first : null);
    final defaultRate = product != null
        ? BalanceCalculator.effectiveRate(customer: widget.customer, product: product)
        : (widget.customer.customRates[_productId] ?? 30.0);

    // Wait until products finish loading before locking initial custom rate
    if (!_rateInitialized) {
      if (product != null) {
        _productId = product.id;
        _syncRate(defaultRate);
        _rateInitialized = true;
      } else if (_rateCtrl.text.isEmpty) {
        _syncRate(defaultRate);
      }
    }

    final rateText = _rateCtrl.text.trim();
    final parsedRate = rateText.isEmpty ? null : double.tryParse(rateText);
    final total = _delivered * (parsedRate != null && parsedRate >= 0 ? parsedRate : 0.0);
    final paidText = _paidCtrl.text.trim();
    final parsedPaid = paidText.isEmpty ? 0.0 : double.tryParse(paidText);
    final paidAmount = parsedPaid ?? 0.0;
    final canSave = QuickDeliverySheet.canSave(
      hasProduct: product != null,
      saving: _saving,
      delivered: _delivered,
      returned: _returned,
      rate: parsedRate,
      paidAmount: parsedPaid,
    );
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final navPadding = MediaQuery.of(context).padding.bottom;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, bottomInset + navPadding + 20),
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
                              '${p.name} (₹${BalanceCalculator.effectiveRate(customer: widget.customer, product: p).toStringAsFixed(0)})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _productId = v;
                        final nextProd = products.where((p) => p.id == v).firstOrNull;
                        if (nextProd != null) {
                          _syncRate(BalanceCalculator.effectiveRate(customer: widget.customer, product: nextProd));
                        }
                      });
                    }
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
              TextField(
                controller: _rateCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Rate (₹)',
                  prefixIcon: Icon(Icons.currency_rupee, size: 18),
                  helperText: 'Prefilled from customer custom rate (editable)',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              SegmentedButton<PaymentMode>(
                segments: const [
                  ButtonSegment(value: PaymentMode.credit, label: Text('Credit')),
                  ButtonSegment(value: PaymentMode.cash, label: Text('Cash')),
                  ButtonSegment(value: PaymentMode.upi, label: Text('UPI')),
                ],
                selected: {_mode},
                onSelectionChanged: (s) {
                  setState(() {
                    _mode = s.first;
                    if (_mode == PaymentMode.cash || _mode == PaymentMode.upi) {
                      final safeTotal = total < 0 ? 0.0 : total;
                      _paidCtrl.text = safeTotal.toStringAsFixed(
                        safeTotal == safeTotal.roundToDouble() ? 0 : 2,
                      );
                    } else {
                      _paidCtrl.text = '0';
                    }
                  });
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _paidCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Amount Paid (optional, default ₹0)',
                  prefixIcon: Icon(Icons.payments_outlined, size: 18),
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
                onPressed: !canSave
                    ? null
                    : () async {
                        final selectedProduct = product!;
                        final validRate = parsedRate!;
                        final validPaid = parsedPaid!;
                        setState(() => _saving = true);
                        try {
                          final now = DateTime.now();
                          final refId = ref.read(currentRefIdProvider);
                          final role = ref.read(userRoleProvider);
                          final delivery = DeliveryModel(
                            id: 'del_${now.millisecondsSinceEpoch}',
                            customerId: widget.customer.id,
                            customerName: widget.customer.name,
                            staffId: refId.isNotEmpty ? refId : role.key,
                            dateKey: AppFormatters.dateKey(now),
                            items: [
                              DeliveryItem(
                                productId: selectedProduct.id,
                                productName: selectedProduct.name,
                                delivered: _delivered,
                                emptyReturned: _returned,
                                rate: validRate,
                              ),
                            ],
                            amountPaid: validPaid,
                            paymentMode: _mode,
                            lat: widget.customer.lat ?? 0.0,
                            lng: widget.customer.lng ?? 0.0,
                            timestamp: now.millisecondsSinceEpoch,
                          );
                          await ref.read(waterRepositoryProvider).recordDelivery(delivery);
                          triggerRefresh(ref);
                          if (context.mounted) Navigator.pop(context, true);
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                backgroundColor: AppTheme.dangerRed,
                                content: Text('Could not record delivery: $e'),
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
          Text(label, style: const TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis),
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
