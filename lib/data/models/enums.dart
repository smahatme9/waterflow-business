enum UserRole {
  admin('admin', 'Master Admin'),
  vendor('vendor', 'Vendor / Owner'),
  staff('staff', 'Delivery Staff'),
  customer('customer', 'Customer');

  const UserRole(this.key, this.label);
  final String key;
  final String label;

  static UserRole fromKey(String? key) {
    return UserRole.values.firstWhere(
      (e) => e.key == key,
      orElse: () => UserRole.vendor,
    );
  }
}

enum SubscriptionPlan {
  trial('trial', '1-Month Free Trial', 30, 0),
  plan4m('plan_4m', '4 Months Plan', 120, 999),
  plan12m('plan_12m', '12 Months Plan', 365, 1999);

  const SubscriptionPlan(this.key, this.label, this.durationDays, this.priceInr);
  final String key;
  final String label;
  final int durationDays;
  final int priceInr;

  static SubscriptionPlan fromKey(String? key) {
    return SubscriptionPlan.values.firstWhere(
      (e) => e.key == key,
      orElse: () => SubscriptionPlan.trial,
    );
  }
}

enum ProductSku {
  jar20l('jar_20l', '20L Normal Jar', 30.0, 200.0),
  bottle20l('bottle_20l', '20L Camper Bottle', 40.0, 250.0),
  bottle2l('bottle_2l', '2L Bottle', 25.0, 0.0),
  bottle1l('bottle_1l', '1L Bottle', 15.0, 0.0),
  bottle500ml('bottle_500ml', '500ml Bottle', 10.0, 0.0),
  bottleBox('bottle_box', 'Bottle Box / Carton', 140.0, 0.0);

  const ProductSku(this.key, this.label, this.defaultPrice, this.defaultDeposit);
  final String key;
  final String label;
  final double defaultPrice;
  final double defaultDeposit;

  static ProductSku fromKey(String? key) {
    return ProductSku.values.firstWhere(
      (e) => e.key == key,
      orElse: () => ProductSku.jar20l,
    );
  }
}

enum PaymentMode {
  cash('cash', 'Cash'),
  upi('upi', 'UPI'),
  credit('credit', 'Credit / Due');

  const PaymentMode(this.key, this.label);
  final String key;
  final String label;

  static PaymentMode fromKey(String? key) {
    return PaymentMode.values.firstWhere(
      (e) => e.key == key,
      orElse: () => PaymentMode.credit,
    );
  }
}

enum OrderStatus {
  pending('pending', 'Pending'),
  accepted('accepted', 'Accepted'),
  assigned('assigned', 'Assigned'),
  delivered('delivered', 'Delivered'),
  cancelled('cancelled', 'Cancelled');

  const OrderStatus(this.key, this.label);
  final String key;
  final String label;

  static OrderStatus fromKey(String? key) {
    return OrderStatus.values.firstWhere(
      (e) => e.key == key,
      orElse: () => OrderStatus.pending,
    );
  }
}

enum BillStatus {
  unpaid('unpaid', 'Unpaid'),
  partial('partial', 'Partial'),
  paid('paid', 'Paid');

  const BillStatus(this.key, this.label);
  final String key;
  final String label;

  static BillStatus fromKey(String? key) {
    return BillStatus.values.firstWhere(
      (e) => e.key == key,
      orElse: () => BillStatus.unpaid,
    );
  }
}

enum MaintenanceCategory {
  plant('plant', 'RO Plant'),
  vehicle('vehicle', 'Delivery Vehicle'),
  other('other', 'Other');

  const MaintenanceCategory(this.key, this.label);
  final String key;
  final String label;

  static MaintenanceCategory fromKey(String? key) {
    return MaintenanceCategory.values.firstWhere(
      (e) => e.key == key,
      orElse: () => MaintenanceCategory.plant,
    );
  }
}
