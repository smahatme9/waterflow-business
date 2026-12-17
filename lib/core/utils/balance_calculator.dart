import '../../data/models/bill_model.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/delivery_model.dart';
import '../../data/models/enums.dart';
import '../../data/models/product_model.dart';

/// Pure, side-effect-free calculation helpers used by repositories and tests.
class BalanceCalculator {
  BalanceCalculator._();

  static double effectiveRate({
    required CustomerModel customer,
    required ProductModel product,
  }) {
    return customer.customRates[product.id] ?? product.unitPrice;
  }

  static CustomerModel applyDelivery(CustomerModel customer, DeliveryModel delivery) {
    final balances = Map<String, int>.from(customer.jarBalances);
    for (final item in delivery.items) {
      final current = balances[item.productId] ?? 0;
      balances[item.productId] = (current + item.delivered - item.emptyReturned).clamp(0, 100000);
    }
    final newDue = customer.dueAmount + delivery.dueDelta;
    return customer.copyWith(
      jarBalances: balances,
      dueAmount: newDue < 0 ? 0.0 : newDue,
    );
  }

  static CustomerModel revertDelivery(CustomerModel customer, DeliveryModel delivery) {
    final balances = Map<String, int>.from(customer.jarBalances);
    for (final item in delivery.items) {
      final current = balances[item.productId] ?? 0;
      balances[item.productId] = (current - item.delivered + item.emptyReturned).clamp(0, 100000);
    }
    final newDue = customer.dueAmount - delivery.dueDelta;
    return customer.copyWith(
      jarBalances: balances,
      dueAmount: newDue < 0 ? 0.0 : newDue,
    );
  }

  static ProductModel applyDeliveryToInventory(ProductModel product, DeliveryItem item) {
    final updatedInUse = (product.stockInUse + item.delivered - item.emptyReturned)
        .clamp(0, product.stockTotal);
    return product.copyWith(stockInUse: updatedInUse);
  }

  static ProductModel revertDeliveryFromInventory(ProductModel product, DeliveryItem item) {
    final updatedInUse = (product.stockInUse - item.delivered + item.emptyReturned)
        .clamp(0, product.stockTotal);
    return product.copyWith(stockInUse: updatedInUse);
  }

  static BillModel computeBill({
    required String id,
    required CustomerModel customer,
    required List<DeliveryModel> deliveries,
    required String periodStart,
    required String periodEnd,
    required int createdAt,
  }) {
    final matching = deliveries.where(
      (d) =>
          d.customerId == customer.id &&
          d.dateKey.compareTo(periodStart) >= 0 &&
          d.dateKey.compareTo(periodEnd) <= 0,
    );
    final total = matching.fold<double>(0.0, (sum, d) => sum + d.billTotal);
    final paid = matching.fold<double>(0.0, (sum, d) => sum + d.amountPaid);
    final BillStatus status;
    if (total <= 0 || paid >= total) {
      status = BillStatus.paid;
    } else if (paid > 0) {
      status = BillStatus.partial;
    } else {
      status = BillStatus.unpaid;
    }
    return BillModel(
      id: id,
      customerId: customer.id,
      customerName: customer.name,
      periodStart: periodStart,
      periodEnd: periodEnd,
      totalAmount: total,
      paidAmount: paid,
      status: status,
      createdAt: createdAt,
    );
  }
}
