import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/auth_helpers.dart';
import '../models/app_config_model.dart';
import '../models/app_user_model.dart';
import '../models/customer_model.dart';
import '../models/enums.dart';
import '../models/staff_model.dart';
import '../models/vendor_model.dart';

enum AccessOutcome {
  allowed,
  adminPanel,
  planExpired,
  accessPaused,
  servicePaused,
}

class AccessCheckResult {
  final AccessOutcome outcome;
  final UserRole role;
  final String vendorId;
  final String refId;
  final String reason;
  final VendorModel? vendor;

  const AccessCheckResult({
    required this.outcome,
    required this.role,
    required this.vendorId,
    this.refId = '',
    this.reason = '',
    this.vendor,
  });

  String get route {
    switch (outcome) {
      case AccessOutcome.adminPanel:
        return '/admin';
      case AccessOutcome.planExpired:
        return '/plan-expired';
      case AccessOutcome.accessPaused:
      case AccessOutcome.servicePaused:
        return '/access-paused';
      case AccessOutcome.allowed:
        return '/dashboard';
    }
  }

  String get statusKey {
    switch (outcome) {
      case AccessOutcome.planExpired:
        return 'expired';
      case AccessOutcome.accessPaused:
        return 'paused';
      case AccessOutcome.servicePaused:
        return 'service_paused';
      case AccessOutcome.adminPanel:
      case AccessOutcome.allowed:
        return 'active';
    }
  }
}

/// Pure function for evaluating SaaS access rules (easy to unit test).
AccessCheckResult evaluateAccess({
  required bool isAdmin,
  required AppUserModel? userProfile,
  required VendorModel? vendor,
  required bool memberActive,
  required int nowMs,
}) {
  if (isAdmin) {
    return AccessCheckResult(
      outcome: AccessOutcome.adminPanel,
      role: UserRole.admin,
      vendorId: userProfile?.vendorId ?? '',
      refId: '',
      vendor: vendor,
    );
  }

  if (userProfile == null) {
    return const AccessCheckResult(
      outcome: AccessOutcome.accessPaused,
      role: UserRole.staff,
      vendorId: '',
      reason: 'Account is not linked to any active water plant.',
    );
  }

  final role = userProfile.role;
  final vId = userProfile.vendorId;

  if (role == UserRole.vendor) {
    if (vendor == null) {
      return AccessCheckResult(
        outcome: AccessOutcome.planExpired,
        role: UserRole.vendor,
        vendorId: vId,
        reason: 'Plant profile not found or removed.',
      );
    }
    if (!vendor.isActive) {
      return AccessCheckResult(
        outcome: AccessOutcome.planExpired,
        role: UserRole.vendor,
        vendorId: vId,
        reason: 'Your plant account has been blocked by the administrator.',
        vendor: vendor,
      );
    }
    if (vendor.isExpiredAt(nowMs)) {
      return AccessCheckResult(
        outcome: AccessOutcome.planExpired,
        role: UserRole.vendor,
        vendorId: vId,
        reason: 'Your subscription plan has expired. Renew to continue.',
        vendor: vendor,
      );
    }
    return AccessCheckResult(
      outcome: AccessOutcome.allowed,
      role: UserRole.vendor,
      vendorId: vId,
      vendor: vendor,
    );
  }

  if (role == UserRole.staff) {
    if (!userProfile.active || !memberActive) {
      return AccessCheckResult(
        outcome: AccessOutcome.accessPaused,
        role: UserRole.staff,
        vendorId: vId,
        refId: userProfile.refId,
        reason: 'Your staff account has been deactivated by the plant owner.',
        vendor: vendor,
      );
    }
    if (vendor != null && !vendor.isSubscriptionActiveAt(nowMs)) {
      return AccessCheckResult(
        outcome: AccessOutcome.accessPaused,
        role: UserRole.staff,
        vendorId: vId,
        refId: userProfile.refId,
        reason: 'The water plant subscription is currently paused or expired.',
        vendor: vendor,
      );
    }
    return AccessCheckResult(
      outcome: AccessOutcome.allowed,
      role: UserRole.staff,
      vendorId: vId,
      refId: userProfile.refId,
      vendor: vendor,
    );
  }

  // Customer
  if (!userProfile.active || !memberActive) {
    return AccessCheckResult(
      outcome: AccessOutcome.servicePaused,
      role: UserRole.customer,
      vendorId: vId,
      refId: userProfile.refId,
      reason: 'Your customer account is currently paused. Contact your water supplier.',
      vendor: vendor,
    );
  }
  if (vendor != null && !vendor.isSubscriptionActiveAt(nowMs)) {
    return AccessCheckResult(
      outcome: AccessOutcome.servicePaused,
      role: UserRole.customer,
      vendorId: vId,
      refId: userProfile.refId,
      reason: 'Service from this water plant is temporarily paused.',
      vendor: vendor,
    );
  }
  return AccessCheckResult(
    outcome: AccessOutcome.allowed,
    role: UserRole.customer,
    vendorId: vId,
    refId: userProfile.refId,
    vendor: vendor,
  );
}

class SaasService {
  SaasService({FirebaseDatabase? database}) : _db = database ?? _defaultDatabase();

  static const _configuredDbUrl = String.fromEnvironment('RTDB_URL');

  static FirebaseDatabase _defaultDatabase() {
    if (_configuredDbUrl.isNotEmpty) {
      return FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: _configuredDbUrl,
      );
    }
    return FirebaseDatabase.instance;
  }

  final FirebaseDatabase _db;
  static const Duration _timeout = AppConstants.rtdbTimeout;

  Future<bool> isAdmin(String uid) async {
    final snap = await _db.ref('admins/$uid').get().timeout(_timeout);
    return snap.exists && snap.value == true;
  }

  Future<AppUserModel?> fetchUserProfile(String uid) async {
    final snap = await _db.ref('users/$uid').get().timeout(_timeout);
    if (!snap.exists || snap.value is! Map) return null;
    return AppUserModel.fromJson(uid, snap.value as Map<dynamic, dynamic>);
  }

  Future<void> saveUserProfile(AppUserModel user) =>
      _db.ref('users/${user.uid}').set(user.toJson()).timeout(_timeout);

  Future<VendorModel?> fetchVendor(String vendorId) async {
    if (vendorId.isEmpty) return null;
    final snap = await _db.ref('vendors/$vendorId').get().timeout(_timeout);
    if (!snap.exists || snap.value is! Map) return null;
    return VendorModel.fromJson(vendorId, snap.value as Map<dynamic, dynamic>);
  }

  Future<List<VendorModel>> listAllVendors() async {
    final snap = await _db.ref('vendors').get().timeout(_timeout);
    if (!snap.exists || snap.value is! Map) return [];
    final map = snap.value as Map<dynamic, dynamic>;
    final list = <VendorModel>[];
    for (final entry in map.entries) {
      if (entry.value is Map) {
        list.add(VendorModel.fromJson(entry.key.toString(), entry.value as Map<dynamic, dynamic>));
      }
    }
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  Future<void> saveVendor(VendorModel vendor) =>
      _db.ref('vendors/${vendor.id}').set(vendor.toJson()).timeout(_timeout);

  Future<void> deleteVendorTree(String vendorId) async {
    final updates = <String, Object?>{
      'vendors/$vendorId': null,
      'products/$vendorId': null,
      'groups/$vendorId': null,
      'staff/$vendorId': null,
      'customers/$vendorId': null,
      'deliveries/$vendorId': null,
      'orders/$vendorId': null,
      'bills/$vendorId': null,
      'expenses/$vendorId': null,
      'maintenance/$vendorId': null,
      'vehicleLoads/$vendorId': null,
    };
    await _db.ref().update(updates).timeout(_timeout);
  }

  Future<bool> isPhoneUsedForTrial(String normalized10Digit) async {
    if (normalized10Digit.length != 10) return false;
    final snap = await _db.ref('usedPhones/$normalized10Digit').get().timeout(_timeout);
    return snap.exists && snap.value == true;
  }

  Future<void> markPhoneUsedForTrial(String normalized10Digit) async {
    if (normalized10Digit.length != 10) return;
    await _db.ref('usedPhones/$normalized10Digit').set(true).timeout(_timeout);
  }

  Future<bool> isStaffActive(String vendorId, String staffId) async {
    if (vendorId.isEmpty || staffId.isEmpty) return false;
    final snap = await _db.ref('staff/$vendorId/$staffId/isActive').get().timeout(_timeout);
    if (!snap.exists) return true;
    return snap.value != false;
  }

  Future<bool> isCustomerActive(String vendorId, String customerId) async {
    if (vendorId.isEmpty || customerId.isEmpty) return false;
    final snap = await _db.ref('customers/$vendorId/$customerId/isActive').get().timeout(_timeout);
    if (!snap.exists) return true;
    return snap.value != false;
  }

  Future<AppConfigModel> fetchAppConfig() async {
    try {
      final snap = await _db.ref('appConfig').get().timeout(_timeout);
      if (!snap.exists || snap.value is! Map) return const AppConfigModel();
      return AppConfigModel.fromJson(snap.value as Map<dynamic, dynamic>);
    } catch (_) {
      return const AppConfigModel();
    }
  }

  Future<void> saveAppConfig(AppConfigModel config) =>
      _db.ref('appConfig').set(config.toJson()).timeout(_timeout);

  Future<AccessCheckResult> resolveUserAccess(String uid) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    bool admin = false;
    try {
      admin = await isAdmin(uid);
    } catch (_) {
      admin = false;
    }
    if (admin) {
      return const AccessCheckResult(
        outcome: AccessOutcome.adminPanel,
        role: UserRole.admin,
        vendorId: '',
      );
    }

    final profile = await fetchUserProfile(uid);
    if (profile == null) {
      return const AccessCheckResult(
        outcome: AccessOutcome.accessPaused,
        role: UserRole.staff,
        vendorId: '',
        reason: 'Account is not registered to any active water plant.',
      );
    }

    VendorModel? vendor;
    try {
      vendor = await fetchVendor(profile.vendorId);
    } catch (_) {
      vendor = null;
    }

    bool memberActive = true;
    if (profile.role == UserRole.staff && profile.refId.isNotEmpty) {
      try {
        memberActive = await isStaffActive(profile.vendorId, profile.refId);
      } catch (_) {}
    } else if (profile.role == UserRole.customer && profile.refId.isNotEmpty) {
      try {
        memberActive = await isCustomerActive(profile.vendorId, profile.refId);
      } catch (_) {}
    }

    return evaluateAccess(
      isAdmin: false,
      userProfile: profile,
      vendor: vendor,
      memberActive: memberActive,
      nowMs: nowMs,
    );
  }

  /// Creates or signs into a secondary Firebase Auth app instance so provisioning
  /// a Staff/Customer account does NOT sign out the currently logged-in Vendor.
  Future<String?> provisionMemberAuth({
    required String vendorId,
    required String plantCode,
    required String phone,
    required String pin,
    required UserRole role,
    required String refId,
  }) async {
    final ten = AuthHelpers.normalize10DigitPhone(phone);
    if (ten.length != 10 || pin.trim().length != 4) return null;

    final email = AuthHelpers.internalMemberEmail(phone: ten, plantCode: plantCode);
    final password = AuthHelpers.pinToPassword(pin);

    FirebaseApp? tempApp;
    try {
      final primaryOptions = Firebase.app().options;
      tempApp = await Firebase.initializeApp(
        name: 'wf_provision_${DateTime.now().millisecondsSinceEpoch}',
        options: primaryOptions,
      );
      final tempAuth = FirebaseAuth.instanceFor(app: tempApp);

      UserCredential cred;
      try {
        cred = await tempAuth
            .createUserWithEmailAndPassword(email: email, password: password)
            .timeout(_timeout);
      } on FirebaseAuthException catch (e) {
        if (e.code == 'email-already-in-use') {
          try {
            cred = await tempAuth
                .signInWithEmailAndPassword(email: email, password: password)
                .timeout(_timeout);
          } catch (_) {
            return null;
          }
        } else {
          rethrow;
        }
      }

      final uid = cred.user?.uid;
      if (uid != null && uid.isNotEmpty) {
        await saveUserProfile(
          AppUserModel(
            uid: uid,
            role: role,
            vendorId: vendorId,
            refId: refId,
            phone: '+91$ten',
            active: true,
          ),
        );
      }
      await tempAuth.signOut();
      return uid;
    } catch (_) {
      return null;
    } finally {
      try {
        await tempApp?.delete();
      } catch (_) {}
    }
  }

  Future<void> syncMemberActiveFlag({
    required String authUid,
    required bool active,
  }) async {
    if (authUid.isEmpty) return;
    await _db.ref('users/$authUid/active').set(active).timeout(_timeout);
  }
}
