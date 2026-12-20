import '../../data/models/bill_model.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/delivery_model.dart';
import '../../data/models/enums.dart';
import '../../data/models/product_model.dart';
import 'formatters.dart';

/// Pure, side-effect-free calculation helpers used by repositories and tests.
class BalanceCalculator {
  BalanceCalculator._();

  static double effectiveRate({
    required CustomerModel customer,
    required ProductModel product,
  }) {
    return customer.customRates[product.id] ?? product.unitPrice;
  }

  /// Applies a delivery to [customer] without clamping `dueAmount` or
  /// `jarBalances` at 0, so negative `dueAmount` represents Advance Credit and
  /// `revertDelivery(applyDelivery(c, d), d)` is an exact inverse (BUG-16).
  static CustomerModel applyDelivery(CustomerModel customer, DeliveryModel delivery) {
    final balances = Map<String, int>.from(customer.jarBalances);
    for (final item in delivery.items) {
      final current = balances[item.productId] ?? 0;
      balances[item.productId] = current + item.delivered - item.emptyReturned;
    }
    final newDue = customer.dueAmount + delivery.dueDelta;
    return customer.copyWith(
      jarBalances: balances,
      dueAmount: newDue,
    );
  }

  static CustomerModel revertDelivery(CustomerModel customer, DeliveryModel delivery) {
    final balances = Map<String, int>.from(customer.jarBalances);
    for (final item in delivery.items) {
      final current = balances[item.productId] ?? 0;
      balances[item.productId] = current - item.delivered + item.emptyReturned;
    }
    final newDue = customer.dueAmount - delivery.dueDelta;
    return customer.copyWith(
      jarBalances: balances,
      dueAmount: newDue,
    );
  }

  /// Remaining unpaid amount on [bill] that should be deducted from customer due
  /// when marking [bill] paid (BUG-06).
  static double billUnpaidDelta(BillModel bill) {
    final delta = bill.totalAmount - bill.paidAmount;
    return delta > 0 ? delta : 0.0;
  }

  /// Computes updated customer `dueAmount` after settling [unpaidDelta] on a bill.
  /// Does NOT clamp at 0 so Advance Credit (negative `dueAmount`) is preserved (V9-E1a).
  static double dueAfterBillSettlement({
    required double currentDue,
    required double unpaidDelta,
  }) {
    final safeDelta = unpaidDelta > 0 ? unpaidDelta : 0.0;
    return currentDue - safeDelta;
  }

  /// Filters [deliveries] strictly to the customer and `[periodStart..periodEnd]`
  /// range of [bill] (BUG-07).
  static List<DeliveryModel> deliveriesForBillPeriod(
    List<DeliveryModel> deliveries,
    BillModel bill,
  ) {
    return deliveries
        .where(
          (d) =>
              d.customerId == bill.customerId &&
              d.dateKey.compareTo(bill.periodStart) >= 0 &&
              d.dateKey.compareTo(bill.periodEnd) <= 0,
        )
        .toList();
  }

  /// Finds an existing bill with the same customer and billing period (BUG-16).
  static BillModel? findDuplicateBill(
    List<BillModel> bills, {
    required String customerId,
    required String periodStart,
    required String periodEnd,
  }) {
    for (final b in bills) {
      if (b.customerId == customerId &&
          b.periodStart == periodStart &&
          b.periodEnd == periodEnd) {
        return b;
      }
    }
    return null;
  }

  /// Finds a bill of the same customer whose period overlaps
  /// `[periodStart..periodEnd]` (inclusive, `yyyy-MM-dd` keys). Overlapping
  /// bills bill the same deliveries twice and let one amount be settled twice.
  static BillModel? findOverlappingBill(
    List<BillModel> bills, {
    required String customerId,
    required String periodStart,
    required String periodEnd,
  }) {
    for (final b in bills) {
      if (b.customerId != customerId) continue;
      if (b.periodStart.compareTo(periodEnd) <= 0 &&
          b.periodEnd.compareTo(periodStart) >= 0) {
        return b;
      }
    }
    return null;
  }

  /// Start date for the NEXT bill of [customerId] in the current month: the day
  /// after the customer's latest bill that ends on/after [monthStart], or
  /// [monthStart] itself when there is no such bill. Guarantees a new bill
  /// never overlaps an existing one.
  static String nextBillStart({
    required List<BillModel> bills,
    required String customerId,
    required String monthStart,
  }) {
    String? latestEnd;
    for (final b in bills) {
      if (b.customerId != customerId) continue;
      if (b.periodEnd.compareTo(monthStart) < 0) continue;
      if (latestEnd == null || b.periodEnd.compareTo(latestEnd) > 0) {
        latestEnd = b.periodEnd;
      }
    }
    if (latestEnd == null) return monthStart;
    final d = DateTime.parse(latestEnd);
    return AppFormatters.dateKey(DateTime(d.year, d.month, d.day + 1));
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
