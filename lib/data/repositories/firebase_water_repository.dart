import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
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

  /// Safely converts an untyped RTDB map into a `Map<String, dynamic>`.
  static Map<String, dynamic> _toStringKeyMap(Map<dynamic, dynamic> raw) {
    return Map<String, dynamic>.fromEntries(
      raw.entries.map((e) => MapEntry(e.key.toString(), e.value)),
    );
  }

  /// Filters an RTDB snapshot value to valid `MapEntry<String, Map>` entries,
  /// skipping null or scalar corrupt children (BUG-19).
  static List<MapEntry<String, Map<dynamic, dynamic>>> extractValidMapEntries(Object? raw) {
    if (raw is! Map) return const [];
    return raw.entries
        .where((e) => e.value is Map)
        .map((e) => MapEntry(e.key.toString(), e.value as Map<dynamic, dynamic>))
        .toList();
  }

  /// Pure RTDB transaction transform for customer `dueAmount` and `jarBalances`
  /// on delivery record / delete (BUG-10, BUG-16).
  static Map<String, dynamic> applyDeliveryToCustomerMap(
    Map<String, dynamic> current,
    DeliveryModel delivery, {
    bool revert = false,
  }) {
    final updated = Map<String, dynamic>.from(current);
    final rawBalances = updated['jarBalances'] is Map
        ? updated['jarBalances'] as Map<dynamic, dynamic>
        : const <dynamic, dynamic>{};
    final balances = <String, int>{
      for (final e in rawBalances.entries)
        e.key.toString(): e.value is num ? (e.value as num).toInt() : (int.tryParse('${e.value ?? ''}') ?? 0),
    };
    for (final item in delivery.items) {
      final cur = balances[item.productId] ?? 0;
      final delta = revert
          ? (-item.delivered + item.emptyReturned)
          : (item.delivered - item.emptyReturned);
      balances[item.productId] = cur + delta;
    }
    final oldDue = (updated['dueAmount'] as num?)?.toDouble() ?? 0.0;
    final dueDelta = revert ? -delivery.dueDelta : delivery.dueDelta;
    updated['jarBalances'] = balances;
    updated['dueAmount'] = oldDue + dueDelta;
    return updated;
  }

  /// Pure RTDB transaction transform for product `stockInUse` on delivery
  /// record / delete (BUG-10).
  static Map<String, dynamic> applyDeliveryItemToProductMap(
    Map<String, dynamic> current,
    DeliveryItem item, {
    bool revert = false,
  }) {
    final updated = Map<String, dynamic>.from(current);
    final stockTotal = (updated['stockTotal'] as num?)?.toInt() ?? 0;
    final stockInUse = (updated['stockInUse'] as num?)?.toInt() ?? 0;
    final delta = revert
        ? (-item.delivered + item.emptyReturned)
        : (item.delivered - item.emptyReturned);
    final maxInUse = stockTotal < 0 ? 0 : stockTotal;
    updated['stockInUse'] = (stockInUse + delta).clamp(0, maxInUse);
    return updated;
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

  /// RTDB subtrees where `database.rules.json` grants Admin `.write` directly
  /// on `<tree>/$vendorId`. The remaining 4 subtrees (`customers`,
  /// `customerDeliveries`, `orders`, `bills`) define `.write` on child nodes
  /// (`$customerId`, `$orderId`, `$billId`), so we delete those at child level.
  static const List<String> vendorDirectSubtrees = [
    'vendors',
    'products',
    'groups',
    'staff',
    'deliveries',
    'expenses',
    'maintenance',
    'vehicleLoads',
  ];

  /// Builds one atomic multi-path update map that deletes all vendor data
  /// subtrees (respecting child-level `.write` rules on `customers`,
  /// `customerDeliveries`, `orders`, and `bills`), every linked `users/{uid}`
  /// profile, and optionally `usedPhones`.
  static Map<String, Object?> vendorCascadeDeleteUpdates({
    required String targetVendorId,
    Iterable<String> customerIds = const [],
    Iterable<String> mirrorCustomerIds = const [],
    Iterable<String> orderIds = const [],
    Iterable<String> billIds = const [],
    Iterable<String> userUids = const [],
    String? normalizedPhone,
  }) {
    final updates = <String, Object?>{};
    for (final tree in vendorDirectSubtrees) {
      updates['$tree/$targetVendorId'] = null;
    }
    final cleanCustomerIds = customerIds.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    for (final cid in cleanCustomerIds) {
      updates['customers/$targetVendorId/$cid'] = null;
    }
    final allMirrorCids = <String>{
      ...cleanCustomerIds,
      ...mirrorCustomerIds.map((id) => id.trim()).where((id) => id.isNotEmpty),
    };
    for (final cid in allMirrorCids) {
      updates['customerDeliveries/$targetVendorId/$cid'] = null;
    }
    for (final oid in orderIds.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet()) {
      updates['orders/$targetVendorId/$oid'] = null;
    }
    for (final bid in billIds.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet()) {
      updates['bills/$targetVendorId/$bid'] = null;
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

  /// Extracts non-empty top-level child keys from a raw RTDB snapshot map.
  static Set<String> extractMapKeys(Object? rawMap) {
    final keys = <String>{};
    if (rawMap is! Map) return keys;
    for (final key in rawMap.keys) {
      final s = key.toString().trim();
      if (s.isNotEmpty) keys.add(s);
    }
    return keys;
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

  /// Extracts distinct `customerId` values from a raw `deliveries/{vid}`
  /// snapshot (`{dateKey: {deliveryId: {customerId: ...}}}`) so stale
  /// `customerDeliveries/{vid}/{cid}` mirrors are also cleaned up.
  static Set<String> extractDeliveryCustomerIds(Object? rawMap) {
    final cids = <String>{};
    if (rawMap is! Map) return cids;
    for (final dayMap in rawMap.values) {
      if (dayMap is! Map) continue;
      for (final delivery in dayMap.values) {
        if (delivery is Map) {
          final cid = (delivery['customerId'] ?? '').toString().trim();
          if (cid.isNotEmpty) cids.add(cid);
        }
      }
    }
    return cids;
  }

  @override
  Future<void> deleteVendor(String targetVendorId, {String? normalizedPhone}) async {
    Future<DataSnapshot?> safeGet(String path) async {
      try {
        return await _get(_db.ref(path));
      } catch (_) {
        return null;
      }
    }

    final snaps = await Future.wait([
      safeGet('staff/$targetVendorId'),
      safeGet('customers/$targetVendorId'),
      safeGet('deliveries/$targetVendorId'),
      safeGet('orders/$targetVendorId'),
      safeGet('bills/$targetVendorId'),
    ]);

    final staffSnap = snaps[0];
    final custSnap = snaps[1];
    final delivSnap = snaps[2];
    final orderSnap = snaps[3];
    final billSnap = snaps[4];

    final linkedUids = <String>{
      if (staffSnap?.exists == true) ...extractAuthUids(staffSnap!.value),
      if (custSnap?.exists == true) ...extractAuthUids(custSnap!.value),
    };
    final customerIds = custSnap?.exists == true ? extractMapKeys(custSnap!.value) : const <String>{};
    final deliveryCustomerIds =
        delivSnap?.exists == true ? extractDeliveryCustomerIds(delivSnap!.value) : const <String>{};
    final orderIds = orderSnap?.exists == true ? extractMapKeys(orderSnap!.value) : const <String>{};
    final billIds = billSnap?.exists == true ? extractMapKeys(billSnap!.value) : const <String>{};

    final updates = vendorCascadeDeleteUpdates(
      targetVendorId: targetVendorId,
      customerIds: customerIds,
      mirrorCustomerIds: deliveryCustomerIds,
      orderIds: orderIds,
      billIds: billIds,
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
    return extractValidMapEntries(snap.value)
        .map((e) => ProductModel.fromJson(e.key, e.value))
        .toList();
  }

  /// Builds the partial RTDB update map for editing a product SKU without
  /// overwriting unrelated fields or clobbering concurrent `stockInUse`
  /// updates when `stockInUse` was not explicitly edited (BUG-E0-2).
  static Map<String, Object?> productEditUpdateMap({
    required double unitPrice,
    required int stockTotal,
    required int stockDamaged,
    int? stockInUse,
  }) =>
      {
        'unitPrice': unitPrice,
        'stockTotal': stockTotal,
        'stockDamaged': stockDamaged,
        if (stockInUse != null) 'stockInUse': stockInUse,
      };

  @override
  Future<void> saveProduct(ProductModel product) =>
      _node('products').child(product.id).set(product.toJson()).timeout(_timeout);

  @override
  Future<void> updateProductFields(
    String productId, {
    required double unitPrice,
    required int stockTotal,
    required int stockDamaged,
    int? stockInUse,
  }) =>
      _node('products')
          .child(productId)
          .update(
            productEditUpdateMap(
              unitPrice: unitPrice,
              stockTotal: stockTotal,
              stockDamaged: stockDamaged,
              stockInUse: stockInUse,
            ),
          )
          .timeout(_timeout);

  @override
  Future<List<GroupModel>> getGroups() async {
    final snap = await _get(_node('groups'));
    if (!snap.exists || snap.value is! Map) return [];
    return extractValidMapEntries(snap.value)
        .map((e) => GroupModel.fromJson(e.key, e.value))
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
    return extractValidMapEntries(snap.value)
        .map((e) => StaffModel.fromJson(e.key, e.value))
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
    return extractValidMapEntries(snap.value)
        .map((e) => CustomerModel.fromJson(e.key, e.value))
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
    if (delivery.customerId.trim().isNotEmpty) {
      await _node('customers').child(delivery.customerId).runTransaction((currentData) {
        if (currentData is! Map) return Transaction.abort();
        final current = _toStringKeyMap(currentData);
        return Transaction.success(applyDeliveryToCustomerMap(current, delivery));
      }).timeout(_timeout);
    }
    for (final item in delivery.items) {
      if (item.productId.trim().isEmpty) continue;
      await _node('products').child(item.productId).runTransaction((currentData) {
        if (currentData is! Map) return Transaction.abort();
        final current = _toStringKeyMap(currentData);
        return Transaction.success(applyDeliveryItemToProductMap(current, item));
      }).timeout(_timeout);
    }
  }

  @override
  Future<void> deleteDelivery(DeliveryModel delivery) async {
    // Guard against concurrent double-delete reverting customer/product balances twice (BUG-10).
    final delTx = await _node('deliveries')
        .child(delivery.dateKey)
        .child(delivery.id)
        .runTransaction((currentData) {
          if (currentData == null) return Transaction.abort();
          return Transaction.success(null);
        })
        .timeout(_timeout);
    if (!delTx.committed) return;

    if (delivery.customerId.trim().isNotEmpty) {
      try {
        await _db
            .ref('customerDeliveries/$vendorId/${delivery.customerId}/${delivery.dateKey}/${delivery.id}')
            .remove()
            .timeout(_timeout);
      } catch (_) {}

      await _node('customers').child(delivery.customerId).runTransaction((currentData) {
        if (currentData is! Map) return Transaction.abort();
        final current = _toStringKeyMap(currentData);
        return Transaction.success(applyDeliveryToCustomerMap(current, delivery, revert: true));
      }).timeout(_timeout);
    }
    for (final item in delivery.items) {
      if (item.productId.trim().isEmpty) continue;
      await _node('products').child(item.productId).runTransaction((currentData) {
        if (currentData is! Map) return Transaction.abort();
        final current = _toStringKeyMap(currentData);
        return Transaction.success(applyDeliveryItemToProductMap(current, item, revert: true));
      }).timeout(_timeout);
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
  Stream<OrderModel> watchNewPendingOrders({required int sinceMs}) {
    if (vendorId.trim().isEmpty) return const Stream<OrderModel>.empty();
    return _node('orders').onChildAdded.where((event) => event.snapshot.value is Map).map((event) {
      final id = event.snapshot.key ?? '';
      return OrderModel.fromJson(id, event.snapshot.value as Map<dynamic, dynamic>);
    }).where((order) => order.status == OrderStatus.pending && order.createdAt >= sinceMs);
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
  Future<void> markBillPaid(BillModel bill) async {
    double unpaidDelta = 0.0;
    final billTx = await _node('bills').child(bill.id).runTransaction((currentData) {
      if (currentData is! Map) return Transaction.abort();
      final current = Map<String, dynamic>.fromEntries(
        currentData.entries.map((e) => MapEntry(e.key.toString(), e.value)),
      );
      if (current['status']?.toString() == BillStatus.paid.key) {
        return Transaction.abort();
      }
      final total = (current['totalAmount'] as num?)?.toDouble() ?? bill.totalAmount;
      final paid = (current['paidAmount'] as num?)?.toDouble() ?? bill.paidAmount;
      unpaidDelta = (total - paid).clamp(0.0, double.infinity).toDouble();
      current['paidAmount'] = total;
      current['status'] = BillStatus.paid.key;
      return Transaction.success(current);
    }).timeout(_timeout);

    if (!billTx.committed || unpaidDelta <= 0 || bill.customerId.trim().isEmpty) {
      return;
    }

    await _node('customers').child(bill.customerId).runTransaction((currentData) {
      if (currentData is! Map) return Transaction.abort();
      final current = Map<String, dynamic>.fromEntries(
        currentData.entries.map((e) => MapEntry(e.key.toString(), e.value)),
      );
      final oldDue = (current['dueAmount'] as num?)?.toDouble() ?? 0.0;
      final nextDue = (oldDue - unpaidDelta).clamp(0.0, double.infinity).toDouble();
      current['dueAmount'] = nextDue;
      return Transaction.success(current);
    }).timeout(_timeout);
  }

  @override
  Future<void> deleteBill(String billId) =>
      _node('bills').child(billId).remove().timeout(_timeout);

  @override
  Future<List<ExpenseModel>> getExpenses() async {
    final snap = await _get(_node('expenses'));
    if (!snap.exists || snap.value is! Map) return [];
    final list = extractValidMapEntries(snap.value)
        .map((e) => ExpenseModel.fromJson(e.key, e.value))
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
    final list = extractValidMapEntries(snap.value)
        .map((e) => MaintenanceModel.fromJson(e.key, e.value))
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
    final list = extractValidMapEntries(snap.value)
        .map((e) => VehicleLoadModel.fromJson(e.key, e.value))
        .toList();
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  @override
  Future<void> saveVehicleLoad(VehicleLoadModel load) =>
      _node('vehicleLoads').child(load.id).set(load.toJson()).timeout(_timeout);
}
