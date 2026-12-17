import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/data/models/enums.dart';
import 'package:waterflow_business/data/repositories/providers.dart';
import 'package:waterflow_business/features/auth/auth_screen.dart';
import 'package:waterflow_business/features/billing/billing_screen.dart';
import 'package:waterflow_business/features/customers/customer_form_screen.dart';
import 'package:waterflow_business/features/customers/monthly_card_screen.dart';
import 'package:waterflow_business/features/dashboard/dashboard_screen.dart';
import 'package:waterflow_business/features/onboarding/onboarding_screen.dart';
import 'package:waterflow_business/features/orders/orders_screen.dart';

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

  testWidgets('Auth screen displays role selector, email login, and hides demo mode', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AuthScreen())),
    );
    expect(find.text('Local Demo Mode'), findsNothing);
    expect(find.text('Vendor'), findsOneWidget);
    expect(find.text('Staff'), findsOneWidget);
    expect(find.text('Customer'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('Email Address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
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
