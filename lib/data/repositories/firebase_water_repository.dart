import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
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

/// Firebase Realtime Database implementation matching `firebase/database.rules.json`.
class FirebaseWaterRepository implements WaterRepository {
  FirebaseWaterRepository({
    required this.vendorId,
    FirebaseDatabase? database,
    this.customerScopedReads = false,
  }) : _db = database ?? _defaultDatabase();

  /// True when the signed-in user is a Customer. Customers are not allowed to
  /// read the plant-wide `deliveries/{vendorId}` tree, so their delivery reads
  /// go to their own mirror `customerDeliveries/{vendorId}/{customerId}`.
  final bool customerScopedReads;

  /// Database paths -> values for one atomic multi-path update that writes (or,
  /// with [remove], deletes) a delivery and its per-customer mirror together.
  static Map<String, Object?> deliveryMirrorUpdates(
    String vendorId,
    DeliveryModel delivery, {
    bool remove = false,
  }) {
    final value = remove ? null : delivery.toJson();
    final updates = <String, Object?>{
      'deliveries/$vendorId/${delivery.dateKey}/${delivery.id}': value,
    };
    if (delivery.customerId.trim().isNotEmpty) {
      updates['customerDeliveries/$vendorId/${delivery.customerId}/${delivery.dateKey}/${delivery.id}'] = value;
    }
    return updates;
  }

  static const _configuredDbUrl = String.fromEnvironment('RTDB_URL');
  static const _timeout = Duration(seconds: 12);

  static FirebaseDatabase _defaultDatabase() {
    if (_configuredDbUrl.isNotEmpty) {
      return FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: _configuredDbUrl,
      );
    }
    return FirebaseDatabase.instance;
  }

  @override
  final String vendorId;
  final FirebaseDatabase _db;

  DatabaseReference _node(String name) => _db.ref('$name/$vendorId');

  Future<DataSnapshot> _get(DatabaseReference ref) => ref.get().timeout(_timeout);

  @override
  Future<bool> isAdmin(String uid) async {
    try {
      final snap = await _get(_db.ref('admins/$uid'));
      return snap.exists && snap.value == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<UserProfileModel?> getUserProfile(String uid) async {
    final snap = await _get(_db.ref('users/$uid'));
    if (!snap.exists || snap.value is! Map) return null;
    return UserProfileModel.fromJson(uid, snap.value as Map<dynamic, dynamic>);
  }

  @override
  Future<void> saveUserProfile(UserProfileModel profile) =>
      _db.ref('users/${profile.uid}').set(profile.toJson()).timeout(_timeout);

  @override
  Future<void> setUserActive(String uid, bool active) async {
    if (uid.trim().isEmpty) return;
    await _db.ref('users/$uid').update({'active': active}).timeout(_timeout);
  }

  @override
  Future<void> deleteUserProfile(String uid) async {
    if (uid.trim().isEmpty) return;
    await _db.ref('users/$uid').remove().timeout(_timeout);
  }

  @override
  Future<bool> isPhoneUsedForTrial(String normalizedPhone) async {
    try {
      final snap = await _get(_db.ref('usedPhones/$normalizedPhone'));
      return snap.exists && snap.value == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> claimTrialPhone(String normalizedPhone) =>
      _db.ref('usedPhones/$normalizedPhone').set(true).timeout(_timeout);

  @override
  Future<void> releaseTrialPhone(String normalizedPhone) async {
    if (normalizedPhone.trim().isEmpty) return;
    await _db.ref('usedPhones/$normalizedPhone').remove().timeout(_timeout);
  }

  @override
  Future<AppConfigModel> getAppConfig() async {
    try {
      final snap = await _get(_db.ref('appConfig'));
      if (!snap.exists || snap.value is! Map) return const AppConfigModel();
      return AppConfigModel.fromJson(snap.value as Map<dynamic, dynamic>);
    } catch (_) {
      return const AppConfigModel();
    }
  }

  @override
  Future<void> saveAppConfig(AppConfigModel config) =>
      _db.ref('appConfig').set(config.toJson()).timeout(_timeout);

  @override
  Future<List<VendorModel>> getAllVendors() async {
    final snap = await _get(_db.ref('vendors'));
    if (!snap.exists || snap.value is! Map) return [];
    final map = snap.value as Map<dynamic, dynamic>;
    final list = <VendorModel>[];
    for (final e in map.entries) {
      if (e.value is Map) {
        list.add(VendorModel.fromJson(e.key.toString(), e.value as Map<dynamic, dynamic>));
      }
    }
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<void> saveVendorById(VendorModel vendor) =>
      _db.ref('vendors/${vendor.id}').set(vendor.toJson()).timeout(_timeout);

  /// All RTDB root subtrees scoped by `$vendorId` that must be purged when
  /// Master Admin deletes a vendor.
  static const List<String> vendorSubtrees = [
    'vendors',
    'products',
    'groups',
    'staff',
    'customers',
    'deliveries',
    'customerDeliveries',
    'orders',
    'bills',
    'expenses',
    'maintenance',
    'vehicleLoads',
  ];

  /// Builds one atomic multi-path update map that deletes all vendor data
  /// subtrees, every linked `users/{uid}` profile, and optionally `usedPhones`.
  static Map<String, Object?> vendorCascadeDeleteUpdates({
    required String targetVendorId,
    Iterable<String> userUids = const [],
    String? normalizedPhone,
  }) {
    final updates = <String, Object?>{};
    for (final tree in vendorSubtrees) {
      updates['$tree/$targetVendorId'] = null;
    }
    final allUids = <String>{
      targetVendorId,
      ...userUids.map((u) => u.trim()).where((u) => u.isNotEmpty),
    };
    for (final uid in allUids) {
      updates['users/$uid'] = null;
    }
    if (normalizedPhone != null && normalizedPhone.trim().isNotEmpty) {
      updates['usedPhones/${normalizedPhone.trim()}'] = null;
    }
    return updates;
  }

  /// Extracts non-empty `authUid` values from a raw `staff/{vid}` or
  /// `customers/{vid}` snapshot map.
  static Set<String> extractAuthUids(Object? rawMap) {
    final uids = <String>{};
    if (rawMap is! Map) return uids;
    for (final entry in rawMap.values) {
      if (entry is Map) {
        final uid = (entry['authUid'] ?? '').toString().trim();
        if (uid.isNotEmpty) uids.add(uid);
      }
    }
    return uids;
  }

  @override
  Future<void> deleteVendor(String targetVendorId, {String? normalizedPhone}) async {
    final linkedUids = <String>{};
    try {
      final staffSnap = await _get(_db.ref('staff/$targetVendorId'));
      if (staffSnap.exists) {
        linkedUids.addAll(extractAuthUids(staffSnap.value));
      }
    } catch (_) {}
    try {
      final custSnap = await _get(_db.ref('customers/$targetVendorId'));
      if (custSnap.exists) {
        linkedUids.addAll(extractAuthUids(custSnap.value));
      }
    } catch (_) {}

    final updates = vendorCascadeDeleteUpdates(
      targetVendorId: targetVendorId,
      userUids: linkedUids,
      normalizedPhone: normalizedPhone,
    );
    await _db.ref().update(updates).timeout(_timeout);
  }

  @override
  Future<VendorModel?> findVendorByPlantCode(String plantCode) async {
    final code = plantCode.trim().toLowerCase();
    if (code.isEmpty) return null;
    try {
      final vendors = await getAllVendors();
      for (final v in vendors) {
        if (v.plantCode.trim().toLowerCase() == code) return v;
      }
    } catch (_) {}
    return null;
  }

  @override
  Future<VendorModel?> getVendorOrNull() async {
    final snap = await _get(_db.ref('vendors/$vendorId'));
    if (!snap.exists || snap.value is! Map) return null;
    return VendorModel.fromJson(vendorId, snap.value as Map<dynamic, dynamic>);
  }

  @override
  Future<VendorModel> getVendor() async {
    final snap = await _get(_db.ref('vendors/$vendorId'));
    if (!snap.exists || snap.value == null) {
      return VendorModel(
        id: vendorId,
        businessName: 'My Water Business',
        ownerName: 'Owner',
        phone: '',
        upiId: '',
        address: '',
        state: 'Maharashtra',
        city: 'Amravati',
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );
    }
    return VendorModel.fromJson(vendorId, snap.value as Map<dynamic, dynamic>);
  }

  @override
  Future<void> saveVendor(VendorModel vendor) =>
      _db.ref('vendors/$vendorId').set(vendor.toJson()).timeout(_timeout);

  @override
  Future<List<ProductModel>> getProducts() async {
    final snap = await _get(_node('products'));
    if (!snap.exists || snap.value is! Map) {
      final defaults = SeedData.products();
      for (final p in defaults) {
        try {
          await saveProduct(p);
        } catch (_) {}
      }
      return defaults;
    }
    final map = snap.value as Map<dynamic, dynamic>;
    return map.entries
        .map((e) => ProductModel.fromJson(e.key.toString(), e.value as Map<dynamic, dynamic>))
        .toList();
  }

  @override
  Future<void> saveProduct(ProductModel product) =>
      _node('products').child(product.id).set(product.toJson()).timeout(_timeout);

  @override
  Future<List<GroupModel>> getGroups() async {
    final snap = await _get(_node('groups'));
    if (!snap.exists || snap.value is! Map) return [];
    final map = snap.value as Map<dynamic, dynamic>;
    return map.entries
        .map((e) => GroupModel.fromJson(e.key.toString(), e.value as Map<dynamic, dynamic>))
        .toList();
  }

  @override
  Future<void> saveGroup(GroupModel group) =>
      _node('groups').child(group.id).set(group.toJson()).timeout(_timeout);

  @override
  Future<void> deleteGroup(String groupId) =>
      _node('groups').child(groupId).remove().timeout(_timeout);

  @override
  Future<List<StaffModel>> getStaff() async {
    final snap = await _get(_node('staff'));
    if (!snap.exists || snap.value is! Map) return [];
    final map = snap.value as Map<dynamic, dynamic>;
    return map.entries
        .map((e) => StaffModel.fromJson(e.key.toString(), e.value as Map<dynamic, dynamic>))
        .toList();
  }

  @override
  Future<void> saveStaff(StaffModel staff) =>
      _node('staff').child(staff.id).set(staff.toJson()).timeout(_timeout);

  @override
  Future<void> deleteStaff(String staffId) =>
      _node('staff').child(staffId).remove().timeout(_timeout);

  @override
  Future<List<CustomerModel>> getCustomers() async {
    final snap = await _get(_node('customers'));
    if (!snap.exists || snap.value is! Map) return [];
    final map = snap.value as Map<dynamic, dynamic>;
    return map.entries
        .map((e) => CustomerModel.fromJson(e.key.toString(), e.value as Map<dynamic, dynamic>))
        .toList();
  }

  @override
  Future<CustomerModel?> getCustomerById(String customerId) async {
    if (customerId.trim().isEmpty) return null;
    final snap = await _get(_node('customers').child(customerId));
    if (!snap.exists || snap.value is! Map) return null;
    return CustomerModel.fromJson(customerId, snap.value as Map<dynamic, dynamic>);
  }

  @override
  Future<void> saveCustomer(CustomerModel customer) =>
      _node('customers').child(customer.id).set(customer.toJson()).timeout(_timeout);

  @override
  Future<void> deleteCustomer(String customerId) =>
      _node('customers').child(customerId).remove().timeout(_timeout);

  @override
  Future<List<DeliveryModel>> getDeliveries({String? dateKey, String? customerId}) async {
    final DatabaseReference base;
    if (customerScopedReads) {
      // Customers can only read their own mirror (see database.rules.json).
      if (customerId == null || customerId.trim().isEmpty) return [];
      base = _db.ref('customerDeliveries/$vendorId/$customerId');
    } else {
      base = _node('deliveries');
    }
    final ref = dateKey != null ? base.child(dateKey) : base;
    final snap = await _get(ref);
    if (!snap.exists || snap.value is! Map) return [];
    final results = <DeliveryModel>[];
    final map = snap.value as Map<dynamic, dynamic>;
    if (dateKey != null) {
      for (final entry in map.entries) {
        if (entry.value is Map) {
          results.add(DeliveryModel.fromJson(entry.key.toString(), entry.value as Map<dynamic, dynamic>));
        }
      }
    } else {
      for (final dayEntry in map.entries) {
        if (dayEntry.value is Map) {
          final dayMap = dayEntry.value as Map<dynamic, dynamic>;
          for (final entry in dayMap.entries) {
            if (entry.value is Map) {
              results.add(DeliveryModel.fromJson(entry.key.toString(), entry.value as Map<dynamic, dynamic>));
            }
          }
        }
      }
    }
    final filtered = customerId == null
        ? results
        : results.where((d) => d.customerId == customerId).toList();
    filtered.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return filtered;
  }

  @override
  Future<void> recordDelivery(DeliveryModel delivery) async {
    await _db.ref().update(deliveryMirrorUpdates(vendorId, delivery)).timeout(_timeout);
    final custSnap = await _get(_node('customers').child(delivery.customerId));
    if (custSnap.exists && custSnap.value is Map) {
      final customer = CustomerModel.fromJson(delivery.customerId, custSnap.value as Map<dynamic, dynamic>);
      await saveCustomer(BalanceCalculator.applyDelivery(customer, delivery));
    }
    final products = await getProducts();
    for (final item in delivery.items) {
      final match = products.where((p) => p.id == item.productId).toList();
      if (match.isNotEmpty) {
        await saveProduct(BalanceCalculator.applyDeliveryToInventory(match.first, item));
      }
    }
  }

  @override
  Future<void> deleteDelivery(DeliveryModel delivery) async {
    await _db.ref().update(deliveryMirrorUpdates(vendorId, delivery, remove: true)).timeout(_timeout);
    final custSnap = await _get(_node('customers').child(delivery.customerId));
    if (custSnap.exists && custSnap.value is Map) {
      final customer = CustomerModel.fromJson(delivery.customerId, custSnap.value as Map<dynamic, dynamic>);
      await saveCustomer(BalanceCalculator.revertDelivery(customer, delivery));
    }
    final products = await getProducts();
    for (final item in delivery.items) {
      final match = products.where((p) => p.id == item.productId).toList();
      if (match.isNotEmpty) {
        await saveProduct(BalanceCalculator.revertDeliveryFromInventory(match.first, item));
      }
    }
  }

  @override
  Future<List<OrderModel>> getOrders({String? customerId}) async {
    final DataSnapshot snap;
    if (customerId != null && customerId.isNotEmpty) {
      snap = await _node('orders')
          .orderByChild('customerId')
          .equalTo(customerId)
          .get()
          .timeout(_timeout);
    } else {
      snap = await _get(_node('orders'));
    }
    if (!snap.exists || snap.value is! Map) return [];
    final map = snap.value as Map<dynamic, dynamic>;
    final list = map.entries
        .where((e) => e.value is Map)
        .map((e) => OrderModel.fromJson(e.key.toString(), e.value as Map<dynamic, dynamic>))
        .toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<void> saveOrder(OrderModel order) =>
      _node('orders').child(order.id).set(order.toJson()).timeout(_timeout);

  @override
  Future<void> updateOrderStatus(String orderId, OrderStatus status, {String? staffId}) async {
    final updates = <String, Object?>{'status': status.key};
    if (staffId != null) updates['assignedStaffId'] = staffId;
    await _node('orders').child(orderId).update(updates).timeout(_timeout);
  }

  @override
  Future<List<BillModel>> getBills({String? customerId}) async {
    final DataSnapshot snap;
    if (customerId != null && customerId.isNotEmpty) {
      snap = await _node('bills')
          .orderByChild('customerId')
          .equalTo(customerId)
          .get()
          .timeout(_timeout);
    } else {
      snap = await _get(_node('bills'));
    }
    if (!snap.exists || snap.value is! Map) return [];
    final map = snap.value as Map<dynamic, dynamic>;
    final list = map.entries
        .where((e) => e.value is Map)
        .map((e) => BillModel.fromJson(e.key.toString(), e.value as Map<dynamic, dynamic>))
        .toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<void> saveBill(BillModel bill) =>
      _node('bills').child(bill.id).set(bill.toJson()).timeout(_timeout);

  @override
  Future<void> deleteBill(String billId) =>
      _node('bills').child(billId).remove().timeout(_timeout);

  @override
  Future<List<ExpenseModel>> getExpenses() async {
    final snap = await _get(_node('expenses'));
    if (!snap.exists || snap.value is! Map) return [];
    final map = snap.value as Map<dynamic, dynamic>;
    final list = map.entries
        .map((e) => ExpenseModel.fromJson(e.key.toString(), e.value as Map<dynamic, dynamic>))
        .toList();
    list.sort((a, b) => b.dateMs.compareTo(a.dateMs));
    return list;
  }

  @override
  Future<void> saveExpense(ExpenseModel expense) =>
      _node('expenses').child(expense.id).set(expense.toJson()).timeout(_timeout);

  @override
  Future<void> deleteExpense(String expenseId) =>
      _node('expenses').child(expenseId).remove().timeout(_timeout);

  @override
  Future<List<MaintenanceModel>> getMaintenanceLogs() async {
    final snap = await _get(_node('maintenance'));
    if (!snap.exists || snap.value is! Map) return [];
    final map = snap.value as Map<dynamic, dynamic>;
    final list = map.entries
        .map((e) => MaintenanceModel.fromJson(e.key.toString(), e.value as Map<dynamic, dynamic>))
        .toList();
    list.sort((a, b) => b.dateMs.compareTo(a.dateMs));
    return list;
  }

  @override
  Future<void> saveMaintenance(MaintenanceModel log) =>
      _node('maintenance').child(log.id).set(log.toJson()).timeout(_timeout);

  @override
  Future<void> deleteMaintenance(String logId) =>
      _node('maintenance').child(logId).remove().timeout(_timeout);

  @override
  Future<List<VehicleLoadModel>> getVehicleLoads() async {
    final snap = await _get(_node('vehicleLoads'));
    if (!snap.exists || snap.value is! Map) return [];
    final map = snap.value as Map<dynamic, dynamic>;
    final list = map.entries
        .map((e) => VehicleLoadModel.fromJson(e.key.toString(), e.value as Map<dynamic, dynamic>))
        .toList();
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  @override
  Future<void> saveVehicleLoad(VehicleLoadModel load) =>
      _node('vehicleLoads').child(load.id).set(load.toJson()).timeout(_timeout);
}
