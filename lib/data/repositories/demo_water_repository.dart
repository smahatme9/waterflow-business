import '../../core/utils/balance_calculator.dart';
import '../demo_data/seed_data.dart';
import '../models/app_config_model.dart';
import '../models/bill_model.dart';
import '../models/customer_model.dart';
import '../models/delivery_model.dart';
import '../models/enums.dart';
import '../models/expense_model.dart';
import '../models/group_model.dart';
import '../models/maintenance_model.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/staff_model.dart';
import '../models/user_profile_model.dart';
import '../models/vehicle_load_model.dart';
import '../models/vendor_model.dart';
import 'water_repository.dart';

/// Complete offline in-memory repository mirroring the Firebase RTDB schema
/// with atomic customer balance and inventory stock recalculations.
/// Used for unit/widget tests only (disabled in production main.dart).
class DemoWaterRepository implements WaterRepository {
  @override
  final String vendorId = SeedData.demoVendorId;

  final Set<String> _usedPhones = {};
  final Map<String, UserProfileModel> _users = {};
  AppConfigModel _appConfig = const AppConfigModel(
    upiId: 'waterflow@upi',
    supportWhatsApp: '919876543210',
    minVersionCode: 1,
    maintenanceMode: false,
  );
  final List<VendorModel> _vendors = [
    SeedData.vendor().copyWith(
      email: 'owner@waterflow.app',
      plantCode: 'WF101',
      plan: 'plan_4m',
      isActive: true,
      startedAt: DateTime.now().subtract(const Duration(days: 10)).millisecondsSinceEpoch,
      expiresAt: DateTime.now().add(const Duration(days: 110)).millisecondsSinceEpoch,
    ),
  ];

  VendorModel _vendor = SeedData.vendor().copyWith(
    email: 'owner@waterflow.app',
    plantCode: 'WF101',
    plan: 'plan_4m',
    isActive: true,
    startedAt: DateTime.now().subtract(const Duration(days: 10)).millisecondsSinceEpoch,
    expiresAt: DateTime.now().add(const Duration(days: 110)).millisecondsSinceEpoch,
  );
  final List<ProductModel> _products = List.of(SeedData.products());
  final List<GroupModel> _groups = List.of(SeedData.groups());
  final List<StaffModel> _staff = List.of(SeedData.staff());
  final List<CustomerModel> _customers = List.of(SeedData.customers());
  final List<DeliveryModel> _deliveries = List.of(SeedData.deliveries());
  final List<OrderModel> _orders = List.of(SeedData.orders());
  final List<BillModel> _bills = List.of(SeedData.bills());
  final List<ExpenseModel> _expenses = List.of(SeedData.expenses());
  final List<MaintenanceModel> _maintenance = List.of(SeedData.maintenance());
  final List<VehicleLoadModel> _vehicleLoads = List.of(SeedData.vehicleLoads());

  @override
  Future<bool> isAdmin(String uid) async => uid == 'admin_demo';

  @override
  Future<UserProfileModel?> getUserProfile(String uid) async => _users[uid];

  @override
  Future<void> saveUserProfile(UserProfileModel profile) async {
    _users[profile.uid] = profile;
  }

  @override
  Future<void> setUserActive(String uid, bool active) async {
    final existing = _users[uid];
    if (existing != null) {
      _users[uid] = UserProfileModel(
        uid: existing.uid,
        role: existing.role,
        vendorId: existing.vendorId,
        refId: existing.refId,
        phone: existing.phone,
        active: active,
      );
    }
  }

  @override
  Future<void> deleteUserProfile(String uid) async {
    _users.remove(uid);
  }

  @override
  Future<bool> isPhoneUsedForTrial(String normalizedPhone) async =>
      _usedPhones.contains(normalizedPhone);

  @override
  Future<void> claimTrialPhone(String normalizedPhone) async {
    _usedPhones.add(normalizedPhone);
  }

  @override
  Future<void> releaseTrialPhone(String normalizedPhone) async {
    _usedPhones.remove(normalizedPhone);
  }

  @override
  Future<AppConfigModel> getAppConfig() async => _appConfig;

  @override
  Future<void> saveAppConfig(AppConfigModel config) async => _appConfig = config;

  @override
  Future<List<VendorModel>> getAllVendors() async => List.unmodifiable(_vendors);

  @override
  Future<void> saveVendorById(VendorModel vendor) async {
    final idx = _vendors.indexWhere((v) => v.id == vendor.id);
    if (idx >= 0) {
      _vendors[idx] = vendor;
    } else {
      _vendors.add(vendor);
    }
    if (vendor.id == vendorId) _vendor = vendor;
  }

  @override
  Future<void> deleteVendor(String targetVendorId, {String? normalizedPhone}) async {
    _vendors.removeWhere((v) => v.id == targetVendorId);
    _users.removeWhere((uid, profile) => uid == targetVendorId || profile.vendorId == targetVendorId);
    if (targetVendorId == vendorId) {
      _products.clear();
      _groups.clear();
      _staff.clear();
      _customers.clear();
      _deliveries.clear();
      _orders.clear();
      _bills.clear();
      _expenses.clear();
      _maintenance.clear();
      _vehicleLoads.clear();
    }
    if (normalizedPhone != null && normalizedPhone.isNotEmpty) {
      _usedPhones.remove(normalizedPhone);
    }
  }

  @override
  Future<VendorModel?> findVendorByPlantCode(String plantCode) async {
    final code = plantCode.trim().toLowerCase();
    for (final v in _vendors) {
      if (v.plantCode.trim().toLowerCase() == code) return v;
    }
    return null;
  }

  @override
  Future<VendorModel> getVendor() async => _vendor;

  @override
  Future<VendorModel?> getVendorOrNull() async {
    final idx = _vendors.indexWhere((v) => v.id == vendorId);
    if (idx < 0) return null;
    return _vendors[idx];
  }

  @override
  Future<void> saveVendor(VendorModel vendor) async {
    _vendor = vendor;
    await saveVendorById(vendor);
  }

  @override
  Future<List<ProductModel>> getProducts() async => List.unmodifiable(_products);

  @override
  Future<void> saveProduct(ProductModel product) async {
    final idx = _products.indexWhere((p) => p.id == product.id);
    if (idx >= 0) {
      _products[idx] = product;
    } else {
      _products.add(product);
    }
  }

  @override
  Future<void> updateProductFields(
    String productId, {
    required double unitPrice,
    required int stockTotal,
    required int stockDamaged,
    int? stockInUse,
  }) async {
    final idx = _products.indexWhere((p) => p.id == productId);
    if (idx < 0) return;
    _products[idx] = _products[idx].copyWith(
      unitPrice: unitPrice,
      stockTotal: stockTotal,
      stockDamaged: stockDamaged,
      stockInUse: stockInUse,
    );
  }

  @override
  Future<List<GroupModel>> getGroups() async => List.unmodifiable(_groups);

  @override
  Future<void> saveGroup(GroupModel group) async {
    final idx = _groups.indexWhere((g) => g.id == group.id);
    if (idx >= 0) {
      _groups[idx] = group;
    } else {
      _groups.add(group);
    }
  }

  @override
  Future<void> deleteGroup(String groupId) async => _groups.removeWhere((g) => g.id == groupId);

  @override
  Future<List<StaffModel>> getStaff() async => List.unmodifiable(_staff);

  @override
  Future<void> saveStaff(StaffModel staff) async {
    final idx = _staff.indexWhere((s) => s.id == staff.id);
    if (idx >= 0) {
      _staff[idx] = staff;
    } else {
      _staff.add(staff);
    }
  }

  @override
  Future<void> deleteStaff(String staffId) async => _staff.removeWhere((s) => s.id == staffId);

  @override
  Future<List<CustomerModel>> getCustomers() async => List.unmodifiable(_customers);

  @override
  Future<CustomerModel?> getCustomerById(String customerId) async {
    for (final c in _customers) {
      if (c.id == customerId) return c;
    }
    return null;
  }

  @override
  Future<void> saveCustomer(CustomerModel customer) async {
    final idx = _customers.indexWhere((c) => c.id == customer.id);
    if (idx >= 0) {
      _customers[idx] = customer;
    } else {
      _customers.add(customer);
    }
  }

  @override
  Future<void> updateCustomerProfile(CustomerModel customer) async {
    final idx = _customers.indexWhere((c) => c.id == customer.id);
    if (idx < 0) {
      _customers.add(customer);
      return;
    }
    final current = _customers[idx];
    // Keep live balances; apply only the editable profile fields.
    _customers[idx] = customer.copyWith(
      dueAmount: current.dueAmount,
      jarBalances: current.jarBalances,
      clearLocation: customer.lat == null || customer.lng == null,
    );
  }

  @override
  Future<void> deleteCustomer(String customerId) async => _customers.removeWhere((c) => c.id == customerId);

  @override
  Future<List<DeliveryModel>> getDeliveries({String? dateKey, String? customerId}) async {
    final list = _deliveries.where((d) {
      if (dateKey != null && d.dateKey != dateKey) return false;
      if (customerId != null && d.customerId != customerId) return false;
      return true;
    }).toList();
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  @override
  Future<void> recordDelivery(DeliveryModel delivery) async {
    _deliveries.removeWhere((d) => d.id == delivery.id);
    _deliveries.add(delivery);

    final cIdx = _customers.indexWhere((c) => c.id == delivery.customerId);
    if (cIdx >= 0) {
      _customers[cIdx] = BalanceCalculator.applyDelivery(_customers[cIdx], delivery);
    }
    for (final item in delivery.items) {
      final pIdx = _products.indexWhere((p) => p.id == item.productId);
      if (pIdx >= 0) {
        _products[pIdx] = BalanceCalculator.applyDeliveryToInventory(_products[pIdx], item);
      }
    }
  }

  @override
  Future<void> deleteDelivery(DeliveryModel delivery) async {
    final existed = _deliveries.any((d) => d.id == delivery.id);
    if (!existed) return;
    _deliveries.removeWhere((d) => d.id == delivery.id);

    final cIdx = _customers.indexWhere((c) => c.id == delivery.customerId);
    if (cIdx >= 0) {
      _customers[cIdx] = BalanceCalculator.revertDelivery(_customers[cIdx], delivery);
    }
    for (final item in delivery.items) {
      final pIdx = _products.indexWhere((p) => p.id == item.productId);
      if (pIdx >= 0) {
        _products[pIdx] = BalanceCalculator.revertDeliveryFromInventory(_products[pIdx], item);
      }
    }
  }

  @override
  Future<List<OrderModel>> getOrders({String? customerId}) async {
    final filtered = customerId == null
        ? List<OrderModel>.from(_orders)
        : _orders.where((o) => o.customerId == customerId).toList();
    filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return filtered;
  }

  @override
  Future<void> saveOrder(OrderModel order) async {
    final idx = _orders.indexWhere((o) => o.id == order.id);
    if (idx >= 0) {
      _orders[idx] = order;
    } else {
      _orders.add(order);
    }
  }

  @override
  Future<void> updateOrderStatus(String orderId, OrderStatus status, {String? staffId}) async {
    final idx = _orders.indexWhere((o) => o.id == orderId);
    if (idx >= 0) {
      _orders[idx] = _orders[idx].copyWith(
        status: status,
        assignedStaffId: staffId ?? _orders[idx].assignedStaffId,
      );
    }
  }

  @override
  Future<void> deleteOrder(String orderId) async => _orders.removeWhere((o) => o.id == orderId);

  @override
  Stream<OrderModel> watchNewPendingOrders({required int sinceMs}) => const Stream<OrderModel>.empty();

  @override
  Future<List<BillModel>> getBills({String? customerId}) async {
    final filtered = customerId == null
        ? List<BillModel>.from(_bills)
        : _bills.where((b) => b.customerId == customerId).toList();
    filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return filtered;
  }

  @override
  Future<void> saveBill(BillModel bill) async {
    final idx = _bills.indexWhere((b) => b.id == bill.id);
    if (idx >= 0) {
      _bills[idx] = bill;
    } else {
      _bills.add(bill);
    }
  }

  @override
  Future<void> markBillPaid(BillModel bill) async {
    final idx = _bills.indexWhere((b) => b.id == bill.id);
    if (idx < 0) return;
    final live = _bills[idx];
    if (live.status == BillStatus.paid) return;
    final unpaidDelta = BalanceCalculator.billUnpaidDelta(live);
    _bills[idx] = live.copyWith(paidAmount: live.totalAmount, status: BillStatus.paid);
    if (unpaidDelta > 0) {
      final cIdx = _customers.indexWhere((c) => c.id == live.customerId);
      if (cIdx >= 0) {
        final nextDue = BalanceCalculator.dueAfterBillSettlement(
          currentDue: _customers[cIdx].dueAmount,
          unpaidDelta: unpaidDelta,
        );
        _customers[cIdx] = _customers[cIdx].copyWith(dueAmount: nextDue);
      }
    }
  }

  @override
  Future<void> deleteBill(String billId) async => _bills.removeWhere((b) => b.id == billId);

  @override
  Future<List<ExpenseModel>> getExpenses() async {
    final sorted = List<ExpenseModel>.from(_expenses)..sort((a, b) => b.dateMs.compareTo(a.dateMs));
    return sorted;
  }

  @override
  Future<void> saveExpense(ExpenseModel expense) async {
    final idx = _expenses.indexWhere((e) => e.id == expense.id);
    if (idx >= 0) {
      _expenses[idx] = expense;
    } else {
      _expenses.add(expense);
    }
  }

  @override
  Future<void> deleteExpense(String expenseId) async => _expenses.removeWhere((e) => e.id == expenseId);

  @override
  Future<List<MaintenanceModel>> getMaintenanceLogs() async {
    final sorted = List<MaintenanceModel>.from(_maintenance)..sort((a, b) => b.dateMs.compareTo(a.dateMs));
    return sorted;
  }

  @override
  Future<void> saveMaintenance(MaintenanceModel log) async {
    final idx = _maintenance.indexWhere((m) => m.id == log.id);
    if (idx >= 0) {
      _maintenance[idx] = log;
    } else {
      _maintenance.add(log);
    }
  }

  @override
  Future<void> deleteMaintenance(String logId) async => _maintenance.removeWhere((m) => m.id == logId);

  @override
  Future<List<VehicleLoadModel>> getVehicleLoads() async {
    final sorted = List<VehicleLoadModel>.from(_vehicleLoads)..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return sorted;
  }

  @override
  Future<void> saveVehicleLoad(VehicleLoadModel load) async {
    _vehicleLoads.add(load);
  }
}
