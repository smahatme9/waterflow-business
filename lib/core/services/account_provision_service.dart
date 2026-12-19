import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/models/enums.dart';
import '../../data/models/user_profile_model.dart';
import '../../data/repositories/providers.dart';
import '../constants/app_constants.dart';

/// Creates Firebase Auth accounts + `users/{uid}` records using a temporary
/// secondary [FirebaseApp] so the currently signed-in Master Admin or Vendor
/// is NEVER logged out when provisioning Vendors, Staff, or Customers.
class AccountProvisionService {
  static const _configuredDbUrl = String.fromEnvironment('RTDB_URL');
  static const _authTimeout = Duration(seconds: 20);
  static const _dbTimeout = Duration(seconds: 12);

  /// Shown when the mobile number already belongs to a login of another plant.
  static const phoneInOtherPlantMessage =
      'This mobile number is already registered with another plant. Please use a different mobile number.';

  /// True when [existingProfile] (the raw `users/{uid}` value) belongs to a
  /// plant other than [vendorId]. Such a profile must never be overwritten.
  @visibleForTesting
  static bool isOwnedByAnotherPlant(Object? existingProfile, String vendorId) {
    if (existingProfile is! Map) return false;
    final owner = (existingProfile['vendorId'] ?? '').toString();
    return owner.isNotEmpty && owner != vendorId;
  }

  /// Reads `users/{uid}` with the signed-in Vendor/Staff session and throws if
  /// the login already belongs to a different plant. Rules answer
  /// `permission-denied` for a profile of another plant, which is treated the
  /// same way (a missing profile reads as empty, never as denied).
  Future<void> _assertNotOwnedByAnotherPlant(
    FirebaseDatabase db,
    String uid,
    String vendorId,
  ) async {
    try {
      final snap = await db.ref('users/$uid').get().timeout(_dbTimeout);
      if (snap.exists && isOwnedByAnotherPlant(snap.value, vendorId)) {
        throw Exception(phoneInOtherPlantMessage);
      }
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw Exception(phoneInOtherPlantMessage);
      }
      rethrow;
    }
  }

  FirebaseDatabase _databaseForApp(FirebaseApp app) {
    final url = _configuredDbUrl.isNotEmpty
        ? _configuredDbUrl
        : (app.options.databaseURL ?? '');
    if (url.isNotEmpty) {
      return FirebaseDatabase.instanceFor(app: app, databaseURL: url);
    }
    return FirebaseDatabase.instanceFor(app: app);
  }

  /// Provisions a new Vendor login from the Master Admin panel.
  Future<String> provisionVendorAccount({
    required String email,
    required String password,
    required String phone,
    bool isDemo = false,
  }) async {
    if (isDemo) {
      return 'vendor_demo_${DateTime.now().millisecondsSinceEpoch}';
    }
    final appName = 'wf_prov_v_${DateTime.now().millisecondsSinceEpoch}';
    final secondaryApp = await Firebase.initializeApp(
      name: appName,
      options: Firebase.app().options,
    );
    try {
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      final cred = await secondaryAuth
          .createUserWithEmailAndPassword(email: email.trim(), password: password)
          .timeout(_authTimeout);
      final uid = cred.user!.uid;

      final db = _databaseForApp(secondaryApp);
      final profile = UserProfileModel(
        uid: uid,
        role: UserRole.vendor,
        vendorId: uid,
        refId: '',
        phone: phone,
        active: true,
      );
      await db.ref('users/$uid').set(profile.toJson()).timeout(_dbTimeout);
      await secondaryAuth.signOut();
      return uid;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        throw Exception('This email is already registered in WaterFlow.');
      }
      throw Exception(e.message ?? 'Could not create vendor login (${e.code}).');
    } finally {
      await secondaryApp.delete();
    }
  }

  /// Provisions (or updates PIN for) a Staff or Customer login using only
  /// 10-digit Mobile Number + 4-Digit PIN (`u_<10digits>@waterflow.app`).
  Future<String> provisionStaffOrCustomer({
    required UserRole role,
    required String vendorId,
    required String refId,
    required String phone,
    required String pin,
    String previousPin = '',
    bool active = true,
    bool isDemo = false,
  }) async {
    assert(role == UserRole.staff || role == UserRole.customer);
    if (isDemo) {
      return 'demo_${role.key}_$refId';
    }

    final email = AppConstants.staffCustomerEmail(phone: phone);
    final password = AppConstants.pinToFirebasePassword(pin);
    final appName = 'wf_prov_u_${DateTime.now().millisecondsSinceEpoch}';
    final secondaryApp = await Firebase.initializeApp(
      name: appName,
      options: Firebase.app().options,
    );

    try {
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      User? user;
      var shouldUpdatePassword = false;

      try {
        final cred = await secondaryAuth
            .createUserWithEmailAndPassword(email: email, password: password)
            .timeout(_authTimeout);
        user = cred.user;
      } on FirebaseAuthException catch (e) {
        if (e.code == 'email-already-in-use') {
          // Account already exists for this phone number.
          // Try signing in with previousPin (if PIN was edited) or current pin.
          final pinEdited = previousPin.length == 4 && previousPin != pin;
          final tryPass = pinEdited ? AppConstants.pinToFirebasePassword(previousPin) : password;
          try {
            final existingCred = await secondaryAuth
                .signInWithEmailAndPassword(email: email, password: tryPass)
                .timeout(_authTimeout);
            user = existingCred.user;
            shouldUpdatePassword = pinEdited;
          } on FirebaseAuthException {
            // Try current PIN directly in case previousPin didn't match.
            try {
              final retryCred = await secondaryAuth
                  .signInWithEmailAndPassword(email: email, password: password)
                  .timeout(_authTimeout);
              user = retryCred.user;
            } on FirebaseAuthException {
              throw Exception(
                'Mobile number already exists with a different PIN. Use the existing PIN or another mobile number.',
              );
            }
          }
        } else {
          throw Exception(e.message ?? 'Could not create login (${e.code}).');
        }
      }

      if (user == null) {
        throw Exception('Could not provision login account.');
      }

      // The users/{uid} profile is written with the signed-in Vendor/Staff
      // session (not the new account's own session), because security rules
      // forbid a Customer/Staff from writing their own role or vendorId.
      final db = _databaseForApp(Firebase.app());

      // Never take over a login that belongs to another plant, and never
      // change its PIN before ownership is confirmed.
      await _assertNotOwnedByAnotherPlant(db, user.uid, vendorId);

      if (shouldUpdatePassword) {
        await user.updatePassword(password).timeout(_authTimeout);
      }

      final profile = UserProfileModel(
        uid: user.uid,
        role: role,
        vendorId: vendorId,
        refId: refId,
        phone: phone,
        active: active,
      );
      await db.ref('users/${user.uid}').set(profile.toJson()).timeout(_dbTimeout);
      await secondaryAuth.signOut();
      return user.uid;
    } finally {
      await secondaryApp.delete();
    }
  }

  /// Best-effort deletion of a Staff or Customer's Firebase Auth user using a
  /// temporary secondary [FirebaseApp] so the signed-in Vendor is never logged
  /// out. Prevents "Mobile number already exists with a different PIN" if the
  /// same contact is re-added later (V9-E1a.2).
  Future<bool> deleteStaffOrCustomerAuth({
    required String phone,
    required String pin,
    bool isDemo = false,
  }) async {
    if (isDemo) return true;
    final cleanPhone = phone.replaceAll(RegExp(r'\D'), '');
    final cleanPin = pin.trim();
    if (cleanPhone.length < 10 || cleanPin.length != 4) return false;

    final email = AppConstants.staffCustomerEmail(phone: phone);
    final password = AppConstants.pinToFirebasePassword(cleanPin);
    final appName = 'wf_del_u_${DateTime.now().millisecondsSinceEpoch}';
    final secondaryApp = await Firebase.initializeApp(
      name: appName,
      options: Firebase.app().options,
    );
    try {
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      final cred = await secondaryAuth
          .signInWithEmailAndPassword(email: email, password: password)
          .timeout(_authTimeout);
      await cred.user?.delete().timeout(_authTimeout);
      return true;
    } on FirebaseAuthException {
      return false;
    } catch (_) {
      return false;
    } finally {
      try {
        await secondaryApp.delete();
      } catch (_) {}
    }
  }

  /// Signs out from FirebaseAuth, clears all cached SharedPreferences keys,
  /// and resets all in-memory auth/session Riverpod providers cleanly.
  static Future<void> signOutAndClearSession(WidgetRef ref) async {
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(AppConstants.prefLastRole);
    await prefs.remove(AppConstants.prefVendorId);
    await prefs.remove(AppConstants.prefRefId);
    await prefs.remove(AppConstants.prefPlantCode);
    await prefs.remove(AppConstants.prefSubActive);
    await prefs.remove(AppConstants.prefSubExpiresAt);

    ref.read(isAuthenticatedProvider.notifier).state = false;
    ref.read(userRoleProvider.notifier).state = UserRole.vendor;
    ref.read(activeVendorIdProvider.notifier).state = '';
    ref.read(currentRefIdProvider.notifier).state = '';
    ref.read(plantCodeProvider.notifier).state = '';
    ref.read(subscriptionActiveProvider.notifier).state = true;
    ref.read(subscriptionExpiresAtProvider.notifier).state = 0;
  }
}
