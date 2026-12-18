import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/core/router/app_router.dart';
import 'package:waterflow_business/core/utils/balance_calculator.dart';
import 'package:waterflow_business/core/utils/phone_validator.dart';
import 'package:waterflow_business/data/models/bill_model.dart';
import 'package:waterflow_business/data/models/customer_model.dart';
import 'package:waterflow_business/data/models/delivery_model.dart';
import 'package:waterflow_business/data/models/enums.dart';
import 'package:waterflow_business/data/models/staff_model.dart';
import 'package:waterflow_business/features/deliveries/deliveries_screen.dart';

void main() {
  group('AppRouterLogic.redirect (BUG-11 + home-reset fix)', () {
    test('forces onboarding when not done', () {
      expect(
        AppRouterLogic.redirect(
          location: '/dashboard',
          onboardingDone: false,
          authed: false,
          role: UserRole.vendor,
          currentRefId: '',
          subActive: true,
          blockReason: null,
        ),
        '/onboarding',
      );
      expect(
        AppRouterLogic.redirect(
          location: '/onboarding',
          onboardingDone: false,
          authed: false,
          role: UserRole.vendor,
          currentRefId: '',
          subActive: true,
          blockReason: null,
        ),
        isNull,
      );
    });

    test('redirects unauthenticated users to /auth', () {
      expect(
        AppRouterLogic.redirect(
          location: '/billing',
          onboardingDone: true,
          authed: false,
          role: UserRole.vendor,
          currentRefId: '',
          subActive: true,
          blockReason: null,
        ),
        '/auth',
      );
      expect(
        AppRouterLogic.redirect(
          location: '/auth',
          onboardingDone: true,
          authed: false,
          role: UserRole.vendor,
          currentRefId: '',
          subActive: true,
          blockReason: null,
        ),
        isNull,
      );
    });

    test('admin is never blocked by maintenance or subscription', () {
      expect(
        AppRouterLogic.redirect(
          location: '/admin',
          onboardingDone: true,
          authed: true,
          role: UserRole.admin,
          currentRefId: '',
          subActive: false,
          blockReason: 'maintenance',
        ),
        isNull,
      );
      expect(
        AppRouterLogic.redirect(
          location: '/auth',
          onboardingDone: true,
          authed: true,
          role: UserRole.admin,
          currentRefId: '',
          subActive: false,
          blockReason: 'update',
        ),
        '/admin',
      );
    });

    test('redirects non-admin to /app-blocked or /subscription-locked', () {
      expect(
        AppRouterLogic.redirect(
          location: '/dashboard',
          onboardingDone: true,
          authed: true,
          role: UserRole.vendor,
          currentRefId: '',
          subActive: true,
          blockReason: 'maintenance',
        ),
        '/app-blocked?reason=maintenance',
      );
      expect(
        AppRouterLogic.redirect(
          location: '/dashboard',
          onboardingDone: true,
          authed: true,
          role: UserRole.vendor,
          currentRefId: '',
          subActive: false,
          blockReason: null,
        ),
        '/subscription-locked',
      );
      expect(
        AppRouterLogic.redirect(
          location: '/settings',
          onboardingDone: true,
          authed: true,
          role: UserRole.vendor,
          currentRefId: '',
          subActive: false,
          blockReason: null,
        ),
        isNull,
      );
    });

    test('blocks customer from vendor/staff routes and other customers', () {
      for (final path in [
        '/staff',
        '/groups',
        '/qr',
        '/maps',
        '/inventory',
        '/accounting',
        '/reports',
        '/maintenance',
        '/customers',
        '/customers/new',
        '/customers/edit/c1',
        '/deliveries',
        '/admin',
        '/c/other',
        '/customers/other',
        '/customers/other/card',
        '/alarm/ord_1',
      ]) {
        expect(
          AppRouterLogic.redirect(
            location: path,
            onboardingDone: true,
            authed: true,
            role: UserRole.customer,
            currentRefId: 'c1',
            subActive: true,
            blockReason: null,
          ),
          '/dashboard',
          reason: 'Customer should be blocked from $path',
        );
      }

      for (final allowed in [
        '/dashboard',
        '/orders',
        '/billing',
        '/settings',
        '/c/c1',
        '/customers/c1',
        '/customers/c1/card',
      ]) {
        expect(
          AppRouterLogic.redirect(
            location: allowed,
            onboardingDone: true,
            authed: true,
            role: UserRole.customer,
            currentRefId: 'c1',
            subActive: true,
            blockReason: null,
          ),
          isNull,
          reason: 'Customer should be allowed on $allowed',
        );
      }
    });

    test('blocks staff from vendor-only screens', () {
      for (final path in [
        '/staff',
        '/accounting',
        '/reports',
        '/maintenance',
        '/groups',
        '/customers/edit/c1',
        '/admin',
      ]) {
        expect(
          AppRouterLogic.redirect(
            location: path,
            onboardingDone: true,
            authed: true,
            role: UserRole.staff,
            currentRefId: 'staff_1',
            subActive: true,
            blockReason: null,
          ),
          '/dashboard',
          reason: 'Staff should be blocked from $path',
        );
      }

      for (final allowed in [
        '/dashboard',
        '/customers',
        '/customers/c1',
        '/deliveries',
        '/orders',
        '/billing',
        '/inventory',
        '/qr',
        '/maps',
        '/settings',
      ]) {
        expect(
          AppRouterLogic.redirect(
            location: allowed,
            onboardingDone: true,
            authed: true,
            role: UserRole.staff,
            currentRefId: 'staff_1',
            subActive: true,
            blockReason: null,
          ),
          isNull,
          reason: 'Staff should be allowed on $allowed',
        );
      }
    });

    test('blocks vendor from /admin', () {
      expect(
        AppRouterLogic.redirect(
          location: '/admin',
          onboardingDone: true,
          authed: true,
          role: UserRole.vendor,
          currentRefId: '',
          subActive: true,
          blockReason: null,
        ),
        '/dashboard',
      );
    });
  });

  group('CustomerModel nullable GPS coords (BUG-12)', () {
    test('defaults to null and parses missing/non-numeric as null', () {
      const c = CustomerModel(
        id: 'c1',
        name: 'A',
        phone: '9876543210',
        address: 'Road',
        qrCodeId: 'WF-c1',
      );
      expect(c.lat, isNull);
      expect(c.lng, isNull);
      expect(c.hasLocation, isFalse);

      final fromMissing = CustomerModel.fromJson('c2', {'name': 'B', 'phone': '1', 'address': 'X'});
      expect(fromMissing.lat, isNull);
      expect(fromMissing.lng, isNull);

      final fromBad = CustomerModel.fromJson('c3', {'name': 'C', 'lat': 'bad', 'lng': ''});
      expect(fromBad.lat, isNull);
      expect(fromBad.lng, isNull);

      final fromValid = CustomerModel.fromJson('c4', {'name': 'D', 'lat': 20.93, 'lng': 77.77});
      expect(fromValid.lat, closeTo(20.93, 0.0001));
      expect(fromValid.lng, closeTo(77.77, 0.0001));
      expect(fromValid.hasLocation, isTrue);

      final cleared = fromValid.copyWith(clearLocation: true);
      expect(cleared.lat, isNull);
      expect(cleared.lng, isNull);
    });
  });

  group('DeliveriesScreen.filterCustomersForQuery (BUG-20)', () {
    final customers = [
      const CustomerModel(id: '1', name: 'Ramesh Kirana', phone: '9876543210', address: 'Main', qrCodeId: 'q1'),
      const CustomerModel(id: '2', name: 'Sita Dairy', phone: '9123456789', address: 'Camp', qrCodeId: 'q2'),
    ];

    test('filters by name and phone case-insensitively', () {
      expect(DeliveriesScreen.filterCustomersForQuery(customers, '').length, 2);
      expect(DeliveriesScreen.filterCustomersForQuery(customers, 'ramesh').single.id, '1');
      expect(DeliveriesScreen.filterCustomersForQuery(customers, '56789').single.id, '2');
      expect(DeliveriesScreen.filterCustomersForQuery(customers, 'zzz'), isEmpty);
    });
  });

  group('P0/P1 regression invariants (Batches A-C)', () {
    test('Mark Paid delta reduces only unpaid portion (BUG-06)', () {
      const bill = BillModel(
        id: 'b1',
        customerId: 'c1',
        customerName: 'Ramesh',
        periodStart: '2026-12-01',
        periodEnd: '2026-12-18',
        totalAmount: 500,
        paidAmount: 200,
        status: BillStatus.partial,
        createdAt: 1000,
      );
      expect(BalanceCalculator.billUnpaidDelta(bill), 300.0);
    });

    test('Bill period filter strictly restricts deliveries (BUG-07)', () {
      const bill = BillModel(
        id: 'b1',
        customerId: 'c1',
        customerName: 'Ramesh',
        periodStart: '2026-12-01',
        periodEnd: '2026-12-15',
        totalAmount: 90,
        paidAmount: 0,
        status: BillStatus.unpaid,
        createdAt: 1000,
      );
      const dIn = DeliveryModel(
        id: 'd1',
        customerId: 'c1',
        customerName: 'Ramesh',
        staffId: 's1',
        dateKey: '2026-12-10',
        items: [DeliveryItem(productId: 'jar_20l', productName: '20L Jar', delivered: 3, emptyReturned: 2, rate: 30)],
        amountPaid: 0,
        paymentMode: PaymentMode.credit,
        timestamp: 1000,
      );
      const dOut = DeliveryModel(
        id: 'd2',
        customerId: 'c1',
        customerName: 'Ramesh',
        staffId: 's1',
        dateKey: '2026-11-28',
        items: [DeliveryItem(productId: 'jar_20l', productName: '20L Jar', delivered: 2, emptyReturned: 2, rate: 30)],
        amountPaid: 0,
        paymentMode: PaymentMode.credit,
        timestamp: 900,
      );
      final filtered = BalanceCalculator.deliveriesForBillPeriod([dIn, dOut], bill);
      expect(filtered.map((d) => d.id).toList(), ['d1']);
    });

    test('Duplicate phone check catches match across staff and customer (BUG-08)', () {
      const staff = [StaffModel(id: 's1', name: 'Ravi', phone: '9876543210', role: 'delivery')];
      const cust = [CustomerModel(id: 'c1', name: 'Meera', phone: '9123456789', address: 'A', qrCodeId: 'q1')];
      expect(PhoneValidator.findPlantDuplicate(phone: '+91 98765-43210', staffList: staff, customerList: cust), isNotNull);
      expect(PhoneValidator.findPlantDuplicate(phone: '9123456789', staffList: staff, customerList: cust), isNotNull);
      expect(PhoneValidator.findPlantDuplicate(phone: '9999988888', staffList: staff, customerList: cust), isNull);
    });
  });
}
