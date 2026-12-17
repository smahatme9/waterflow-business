import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/core/router/app_router.dart';
import 'package:waterflow_business/core/services/pdf_bill_service.dart';
import 'package:waterflow_business/core/utils/auth_helpers.dart';
import 'package:waterflow_business/data/models/app_config_model.dart';
import 'package:waterflow_business/data/models/app_user_model.dart';
import 'package:waterflow_business/data/models/delivery_model.dart';
import 'package:waterflow_business/data/models/enums.dart';
import 'package:waterflow_business/data/models/vendor_model.dart';
import 'package:waterflow_business/data/repositories/saas_service.dart';

void main() {
  test('AuthHelpers normalizes phone, builds deterministic email, and pads PIN password', () {
    expect(AuthHelpers.normalize10DigitPhone('+91 98765-43210'), '9876543210');
    expect(AuthHelpers.normalize10DigitPhone('09876543210'), '9876543210');
    expect(AuthHelpers.normalize10DigitPhone('12345'), '');
    expect(AuthHelpers.formatE164Phone('9876543210'), '+919876543210');
    expect(
      AuthHelpers.internalMemberEmail(phone: '9876543210', plantCode: 'WF101A'),
      'wf101a_9876543210@waterflow.app',
    );
    expect(AuthHelpers.pinToPassword('4321').length >= 6, isTrue);
    final url = AuthHelpers.buildWhatsAppShareUrl(phone: '9876543210', message: 'Hello PIN 1234');
    expect(url, contains('https://wa.me/919876543210'));
    expect(url, contains('Hello'));
  });

  test('VendorModel subscription expiry and expiringSoon helpers work accurately', () {
    const now = 1000000000000;
    const dayMs = 86400000;
    final activeTrial = VendorModel(
      id: 'v1',
      businessName: 'Aqua',
      ownerName: 'Raj',
      phone: '+919999999999',
      upiId: '',
      address: '',
      state: 'Maharashtra',
      city: 'Amravati',
      plan: 'trial',
      isActive: true,
      startedAt: now,
      expiresAt: now + dayMs * 5,
      createdAt: now,
    );
    expect(activeTrial.isSubscriptionActiveAt(now), isTrue);
    expect(activeTrial.isExpiringSoonAt(now), isTrue);
    expect(activeTrial.daysRemainingAt(now), 5);
    expect(activeTrial.statusLabelAt(now), 'Trial');

    final expired = activeTrial.copyWith(expiresAt: now - 1000);
    expect(expired.isExpiredAt(now), isTrue);
    expect(expired.isSubscriptionActiveAt(now), isFalse);
    expect(expired.statusLabelAt(now), 'Expired');

    final blocked = activeTrial.copyWith(isActive: false);
    expect(blocked.isSubscriptionActiveAt(now), isFalse);
    expect(blocked.statusLabelAt(now), 'Blocked');
  });

  test('evaluateAccess enforces role routing, expiry lock, and staff/customer isolation', () {
    const now = 1000000000000;
    const dayMs = 86400000;
    final activeVendor = VendorModel(
      id: 'v1',
      businessName: 'Aqua',
      ownerName: 'Raj',
      phone: '+919999999999',
      upiId: '',
      address: '',
      state: 'Maharashtra',
      city: 'Amravati',
      plan: 'plan_4m',
      isActive: true,
      expiresAt: now + dayMs * 60,
      createdAt: now,
    );
    final expiredVendor = activeVendor.copyWith(expiresAt: now - 1000);

    expect(
      evaluateAccess(isAdmin: true, userProfile: null, vendor: null, memberActive: true, nowMs: now).route,
      '/admin',
    );
    expect(
      evaluateAccess(
        isAdmin: false,
        userProfile: const AppUserModel(uid: 'v1', role: UserRole.vendor, vendorId: 'v1'),
        vendor: expiredVendor,
        memberActive: true,
        nowMs: now,
      ).outcome,
      AccessOutcome.planExpired,
    );
    expect(
      evaluateAccess(
        isAdmin: false,
        userProfile: const AppUserModel(uid: 's1', role: UserRole.staff, vendorId: 'v1', refId: 'st1'),
        vendor: activeVendor,
        memberActive: false,
        nowMs: now,
      ).outcome,
      AccessOutcome.accessPaused,
    );
    expect(
      evaluateAccess(
        isAdmin: false,
        userProfile: const AppUserModel(uid: 'c1', role: UserRole.customer, vendorId: 'v1', refId: 'cu1'),
        vendor: activeVendor,
        memberActive: false,
        nowMs: now,
      ).outcome,
      AccessOutcome.servicePaused,
    );
    expect(
      evaluateAccess(
        isAdmin: false,
        userProfile: const AppUserModel(uid: 'c1', role: UserRole.customer, vendorId: 'v1', refId: 'cu1'),
        vendor: activeVendor,
        memberActive: true,
        nowMs: now,
      ).outcome,
      AccessOutcome.allowed,
    );
  });

  test('resolveInitialRoute restores persistent auto-login state cleanly', () {
    expect(resolveInitialRoute(onboardingDone: false, authed: false, role: UserRole.vendor, accessStatus: 'active'), '/onboarding');
    expect(resolveInitialRoute(onboardingDone: true, authed: false, role: UserRole.vendor, accessStatus: 'active'), '/auth');
    expect(resolveInitialRoute(onboardingDone: true, authed: true, role: UserRole.admin, accessStatus: 'active'), '/admin');
    expect(resolveInitialRoute(onboardingDone: true, authed: true, role: UserRole.vendor, accessStatus: 'expired'), '/plan-expired');
    expect(resolveInitialRoute(onboardingDone: true, authed: true, role: UserRole.staff, accessStatus: 'paused'), '/access-paused');
    expect(resolveInitialRoute(onboardingDone: true, authed: true, role: UserRole.customer, accessStatus: 'service_paused'), '/access-paused');
    expect(resolveInitialRoute(onboardingDone: true, authed: true, role: UserRole.vendor, accessStatus: 'active'), '/dashboard');
  });

  test('AppUserModel and AppConfigModel round-trip serialize cleanly', () {
    const u = AppUserModel(uid: 'u1', role: UserRole.staff, vendorId: 'v1', refId: 's1', phone: '+919999999999', active: true);
    final u2 = AppUserModel.fromJson('u1', u.toJson());
    expect(u2.role, UserRole.staff);
    expect(u2.vendorId, 'v1');
    expect(u2.refId, 's1');

    const cfg = AppConfigModel(upiId: 'admin@upi', supportWhatsApp: '919999999999', minVersionCode: 2, maintenanceMode: false);
    final cfg2 = AppConfigModel.fromJson(cfg.toJson());
    expect(cfg2.upiId, 'admin@upi');
    expect(cfg2.minVersionCode, 2);
  });

  test('PdfBillService formats delivery date and time from timestamp', () {
    final dt = DateTime(2026, 12, 17, 16, 10);
    final d = DeliveryModel(
      id: 'd1',
      customerId: 'c1',
      customerName: 'Test',
      staffId: 's1',
      dateKey: '2026-12-17',
      items: const [],
      amountPaid: 0,
      paymentMode: PaymentMode.credit,
      timestamp: dt.millisecondsSinceEpoch,
    );
    final formatted = PdfBillService.formatDeliveryDateTime(d);
    expect(formatted, contains('17 Dec'));
    expect(formatted, contains('04:10 PM'));
  });
}
