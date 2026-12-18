import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/data/models/customer_model.dart';
import 'package:waterflow_business/data/models/enums.dart';
import 'package:waterflow_business/data/repositories/providers.dart';
import 'package:waterflow_business/features/admin/master_admin_screen.dart';
import 'package:waterflow_business/features/auth/auth_screen.dart';
import 'package:waterflow_business/features/billing/billing_screen.dart';
import 'package:waterflow_business/features/customers/customer_form_screen.dart';
import 'package:waterflow_business/features/customers/monthly_card_screen.dart';
import 'package:waterflow_business/features/dashboard/dashboard_screen.dart';
import 'package:waterflow_business/features/deliveries/quick_delivery_sheet.dart';
import 'package:waterflow_business/features/onboarding/onboarding_screen.dart';
import 'package:waterflow_business/features/orders/orders_screen.dart';
import 'package:waterflow_business/features/staff/staff_screen.dart';
import 'package:waterflow_business/features/subscription/app_blocked_screen.dart';
import 'package:waterflow_business/features/subscription/subscription_locked_screen.dart';

void _setPhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  testWidgets('Onboarding renders first slide title', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: OnboardingScreen())),
    );
    expect(find.text('Track Every Jar & Bottle'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
  });

  testWidgets('Auth screen displays clean 2-tab SaaS login with Mobile + PIN only', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AuthScreen())),
    );
    expect(find.text('Local Demo Mode'), findsNothing);
    expect(find.text('Staff / Customer'), findsOneWidget);
    expect(find.text('Plant Owner (Vendor)'), findsOneWidget);
    expect(find.text('10-digit Mobile Number'), findsOneWidget);
    expect(find.text('4-Digit PIN'), findsOneWidget);
    expect(find.text('Plant Code (Optional)'), findsNothing);
  });

  testWidgets('Master Admin screen renders KPIs and vendor filters', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [userRoleProvider.overrideWith((_) => UserRole.admin)],
        child: const MaterialApp(home: MasterAdminScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Master Admin'), findsOneWidget);
    expect(find.text('Total Vendors'), findsOneWidget);
    expect(find.text('Active (Paid + Trial)'), findsOneWidget);
    expect(find.text('App Config'), findsOneWidget);
    expect(find.text('Add Vendor'), findsOneWidget);
  });

  testWidgets('Staff screen renders staff list and Add Staff button', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [userRoleProvider.overrideWith((_) => UserRole.vendor)],
        child: const MaterialApp(home: StaffScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Delivery Staff'), findsOneWidget);
    expect(find.text('Add Staff'), findsOneWidget);
    expect(find.text('Share Login'), findsWidgets);
    expect(find.text('Edit'), findsWidgets);
  });

  testWidgets('SubscriptionLockedScreen shows renewal plans for vendor', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [userRoleProvider.overrideWith((_) => UserRole.vendor)],
        child: const MaterialApp(home: SubscriptionLockedScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Plan Expired / Renew Subscription'), findsOneWidget);
    expect(find.text('₹999'), findsOneWidget);
    expect(find.text('₹1,999'), findsOneWidget);
    expect(find.text('Check Renewal Status'), findsOneWidget);
  });

  testWidgets('QuickDeliverySheet defaults to Credit, ₹0 paid, and editable Rate', (tester) async {
    _setPhoneViewport(tester);
    const customer = CustomerModel(
      id: 'cust_test',
      name: 'Test Customer',
      phone: '9876543210',
      address: 'Main Road',
      qrCodeId: 'WF-test',
      customRates: {'jar_20l': 20.0},
    );
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: QuickDeliverySheet(customer: customer))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Rate (₹)'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    expect(find.text('Amount Paid (optional, default ₹0)'), findsOneWidget);
    expect(find.text('Save Entry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Vendor dashboard shows full KPIs and admin modules', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [userRoleProvider.overrideWith((_) => UserRole.vendor)],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text("Today's Overview"), findsOneWidget);
    expect(find.text('Total Market Due'), findsOneWidget);
    expect(find.text('Accounting'), findsOneWidget);
  });

  testWidgets('Staff dashboard hides admin modules and shows field tools', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [userRoleProvider.overrideWith((_) => UserRole.staff)],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('My Route Today'), findsOneWidget);
    expect(find.text('Field Tools'), findsOneWidget);
    expect(find.text('Accounting'), findsNothing);
    expect(find.text('Total Market Due'), findsNothing);
  });

  testWidgets('Customer dashboard shows only personal account widgets', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [userRoleProvider.overrideWith((_) => UserRole.customer)],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('My Jars in Use'), findsOneWidget);
    expect(find.text('Place New Water Order'), findsOneWidget);
    expect(find.text('Accounting'), findsNothing);
    expect(find.text('Total Market Due'), findsNothing);
  });

  testWidgets('Customer Orders screen hides vendor actions', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [userRoleProvider.overrideWith((_) => UserRole.customer)],
        child: const MaterialApp(home: OrdersScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('My Orders'), findsOneWidget);
    expect(find.text('Assign Staff'), findsNothing);
    expect(find.text('Accept'), findsNothing);
  });

  testWidgets('Customer Billing screen hides Generate Bill and Mark Paid', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [userRoleProvider.overrideWith((_) => UserRole.customer)],
        child: const MaterialApp(home: BillingScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('My PDF Bills'), findsOneWidget);
    expect(find.text('Generate Bill'), findsNothing);
    expect(find.text('Mark Paid'), findsNothing);
  });

  testWidgets('CustomerFormScreen validates required fields', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: CustomerFormScreen())),
    );
    await tester.pumpAndSettle();
    final saveBtn = find.text('Save Customer');
    await tester.ensureVisible(saveBtn);
    await tester.pumpAndSettle();
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Name is required'));
    await tester.pumpAndSettle();
    expect(find.text('Name is required'), findsOneWidget);
    expect(find.text('Enter a valid phone number'), findsOneWidget);
    expect(find.text('Address is required'), findsOneWidget);
  });

  testWidgets('MonthlyCardScreen renders calendar grid without overflow', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: MonthlyCardScreen(customerId: 'cust_1'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AppBlockedScreen shows maintenance and update messages (BUG-17)', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AppBlockedScreen(reason: 'maintenance'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Under Maintenance'), findsOneWidget);
    expect(find.text('Check Again'), findsOneWidget);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AppBlockedScreen(reason: 'update'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Please Update the App'), findsOneWidget);
  });
}
