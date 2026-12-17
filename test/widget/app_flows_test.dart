import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/data/models/customer_model.dart';
import 'package:waterflow_business/data/models/enums.dart';
import 'package:waterflow_business/data/repositories/providers.dart';
import 'package:waterflow_business/features/admin/admin_screen.dart';
import 'package:waterflow_business/features/auth/auth_screen.dart';
import 'package:waterflow_business/features/billing/billing_screen.dart';
import 'package:waterflow_business/features/customers/customer_form_screen.dart';
import 'package:waterflow_business/features/customers/monthly_card_screen.dart';
import 'package:waterflow_business/features/dashboard/dashboard_screen.dart';
import 'package:waterflow_business/features/deliveries/quick_delivery_sheet.dart';
import 'package:waterflow_business/features/onboarding/onboarding_screen.dart';
import 'package:waterflow_business/features/orders/orders_screen.dart';
import 'package:waterflow_business/features/subscription/access_paused_screen.dart';
import 'package:waterflow_business/features/subscription/plan_expired_screen.dart';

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

  testWidgets('Auth screen displays clean 2-tab layout with no demo mode or manual role switcher', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AuthScreen())),
    );
    expect(find.text('Local Demo Mode'), findsNothing);
    expect(find.text('Staff / Customer'), findsOneWidget);
    expect(find.text('Plant Owner (Vendor)'), findsOneWidget);
    // Default tab is Staff / Customer
    expect(find.text('10-Digit Mobile Number'), findsOneWidget);
    expect(find.text('4-Digit PIN'), findsOneWidget);
    expect(find.text('Plant Code (Optional)'), findsOneWidget);

    // Switch to Plant Owner tab
    await tester.tap(find.text('Plant Owner (Vendor)'));
    await tester.pumpAndSettle();
    expect(find.text('Email Address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('New Plant? Start 1-Month Free Trial'), findsOneWidget);
  });

  testWidgets('PlanExpiredScreen renders renewal plans and UPI/WhatsApp buttons', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: PlanExpiredScreen())),
    );
    await tester.pumpAndSettle();
    expect(find.text('4 Months Plan'), findsOneWidget);
    expect(find.text('₹999'), findsOneWidget);
    expect(find.text('12 Months Plan'), findsOneWidget);
    expect(find.text('₹1,999'), findsOneWidget);
    expect(find.text('Send Screenshot Proof on WhatsApp'), findsOneWidget);
  });

  testWidgets('AccessPausedScreen shows Service Paused for customer and Access Paused for staff', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [userRoleProvider.overrideWith((_) => UserRole.customer)],
        child: const MaterialApp(home: AccessPausedScreen()),
      ),
    );
    expect(find.text('Service Paused'), findsWidgets);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [userRoleProvider.overrideWith((_) => UserRole.staff)],
        child: const MaterialApp(home: AccessPausedScreen()),
      ),
    );
    expect(find.text('Access Paused'), findsWidgets);
  });

  testWidgets('AdminScreen renders KPIs, App Config, and filter chips', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AdminScreen())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Master Admin Panel'), findsOneWidget);
    expect(find.text('Total Vendors'), findsOneWidget);
    expect(find.text('App Config'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Expired'), findsOneWidget);
  });

  testWidgets('QuickDeliverySheet defaults to Credit, ₹0 paid, custom rate editable, and uses SafeArea', (tester) async {
    _setPhoneViewport(tester);
    const customer = CustomerModel(
      id: 'cust_test',
      name: 'Rate Test Customer',
      phone: '9999999999',
      address: 'Main Road',
      qrCodeId: 'WF-test',
      customRates: {'jar_20l': 20},
    );
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: QuickDeliverySheet(customer: customer)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SafeArea), findsWidgets);
    expect(find.text('Rate (₹)'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    expect(find.text('Amount Paid (optional, default ₹0)'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('Save Entry'), findsOneWidget);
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
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: CustomerFormScreen())),
    );
    await tester.pumpAndSettle();
    final saveBtn = find.text('Save Customer');
    await tester.scrollUntilVisible(saveBtn, 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Name is required'), -200, scrollable: find.byType(Scrollable).first);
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
}
