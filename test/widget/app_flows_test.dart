import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/features/auth/auth_screen.dart';
import 'package:waterflow_business/features/customers/customer_form_screen.dart';
import 'package:waterflow_business/features/dashboard/dashboard_screen.dart';
import 'package:waterflow_business/features/onboarding/onboarding_screen.dart';

void main() {
  testWidgets('Onboarding renders first slide title', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: OnboardingScreen())),
    );
    expect(find.text('Track Every Jar & Bottle'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
  });

  testWidgets('Auth screen displays role selector and demo mode button', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AuthScreen())),
    );
    expect(find.text('Local Demo Mode'), findsOneWidget);
    expect(find.text('Vendor'), findsOneWidget);
    expect(find.text('Staff'), findsOneWidget);
    expect(find.text('Customer'), findsOneWidget);
  });

  testWidgets('Dashboard renders KPI cards', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: DashboardScreen())),
    );
    await tester.pumpAndSettle();
    expect(find.text("Today's Overview"), findsOneWidget);
    expect(find.text('Deliveries Today'), findsOneWidget);
    expect(find.text('Total Market Due'), findsOneWidget);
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
}
