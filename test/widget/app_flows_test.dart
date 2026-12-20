import 'package:waterflow_business/features/customers/customer_detail_screen.dart';
import 'package:waterflow_business/data/models/staff_model.dart';
import 'package:waterflow_business/data/models/bill_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:waterflow_business/data/models/customer_model.dart';
import 'package:waterflow_business/features/inventory/inventory_screen.dart';
import 'package:waterflow_business/features/deliveries/deliveries_screen.dart';
import 'package:waterflow_business/data/models/order_model.dart';
import 'package:waterflow_business/data/models/delivery_model.dart';
import 'package:waterflow_business/core/services/alarm_screen_channel.dart';
import 'package:waterflow_business/core/utils/formatters.dart';
import 'package:waterflow_business/data/models/enums.dart';
import 'package:waterflow_business/data/models/vendor_model.dart';
import 'package:waterflow_business/data/repositories/demo_water_repository.dart';
import 'package:waterflow_business/data/repositories/providers.dart';
import 'package:waterflow_business/features/admin/master_admin_screen.dart';
import 'package:waterflow_business/features/auth/auth_screen.dart';
import 'package:waterflow_business/features/billing/billing_screen.dart';
import 'package:waterflow_business/features/customers/customer_form_screen.dart';
import 'package:waterflow_business/features/customers/monthly_card_screen.dart';
import 'package:waterflow_business/features/dashboard/dashboard_screen.dart';
import 'package:waterflow_business/features/deliveries/quick_delivery_sheet.dart';
import 'package:waterflow_business/features/onboarding/onboarding_screen.dart';
import 'package:waterflow_business/features/orders/order_alarm_screen.dart';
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

  testWidgets('Staff Billing screen hides Generate Bill (only the owner can write bills)', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [userRoleProvider.overrideWith((_) => UserRole.staff)],
        child: const MaterialApp(home: BillingScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('PDF Bills & Invoices'), findsOneWidget);
    expect(find.text('Generate Bill'), findsNothing);
  });

  testWidgets('Vendor Billing screen shows Generate Bill', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [userRoleProvider.overrideWith((_) => UserRole.vendor)],
        child: const MaterialApp(home: BillingScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Generate Bill'), findsOneWidget);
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

  testWidgets('QuickDeliverySheet auto-fills paid on Cash/UPI and disables Save on invalid input (BUG-18)', (tester) async {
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

    // Switch to Cash -> Amount Paid auto-fills with total (1 * 20 = 20)
    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();
    final paidField = tester.widget<TextField>(
      find.widgetWithText(TextField, 'Amount Paid (optional, default ₹0)'),
    );
    expect(paidField.controller?.text, '20');

    // Switch back to Credit -> resets paid to 0
    await tester.tap(find.text('Credit'));
    await tester.pumpAndSettle();
    expect(paidField.controller?.text, '0');

    // Enter negative rate -> Save Entry button becomes disabled
    await tester.enterText(find.widgetWithText(TextField, 'Rate (₹)'), '-5');
    await tester.pumpAndSettle();
    final saveFinder = find.ancestor(
      of: find.text('Save Entry'),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );
    final saveBtn = tester.widget<ButtonStyleButton>(saveFinder.first);
    expect(saveBtn.onPressed, isNull);
  });

  testWidgets('Customer dashboard hides UPI button when vendor upiId is blank and shows Advance Credit (BUG-07, BUG-16)', (tester) async {
    _setPhoneViewport(tester);
    const blankUpiVendor = VendorModel(
      id: 'v1',
      businessName: 'Pure Plant',
      ownerName: 'Owner',
      phone: '9999999999',
      upiId: '',
      address: 'Road',
      state: 'Maharashtra',
      city: 'Amravati',
      createdAt: 1000,
    );
    const dueCustomer = CustomerModel(
      id: 'cust_due',
      name: 'Due Customer',
      phone: '9876543210',
      address: 'Road',
      qrCodeId: 'WF-due',
      dueAmount: 150,
    );

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('cust_dashboard_blank_upi'),
        overrides: [
          userRoleProvider.overrideWith((_) => UserRole.customer),
          currentRefIdProvider.overrideWith((_) => 'cust_due'),
          vendorProvider.overrideWith((_) async => blankUpiVendor),
          customersProvider.overrideWith((_) async => [dueCustomer]),
        ],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Pay Due via UPI'), findsNothing);

    const advanceCustomer = CustomerModel(
      id: 'cust_adv',
      name: 'Advance Customer',
      phone: '9876543211',
      address: 'Road',
      qrCodeId: 'WF-adv',
      dueAmount: -75,
    );
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('cust_dashboard_advance_credit'),
        overrides: [
          userRoleProvider.overrideWith((_) => UserRole.customer),
          currentRefIdProvider.overrideWith((_) => 'cust_adv'),
          vendorProvider.overrideWith((_) async => blankUpiVendor.copyWith(upiId: 'plant@upi')),
          customersProvider.overrideWith((_) async => [advanceCustomer]),
        ],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Advance Credit'), findsOneWidget);
    expect(find.textContaining('Pay Due via UPI'), findsNothing);
  });

  testWidgets('InventoryScreen shows SKU edit button only for Vendor role (BUG-09)', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('inventory_vendor'),
        overrides: [userRoleProvider.overrideWith((_) => UserRole.vendor)],
        child: const MaterialApp(home: InventoryScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Edit SKU'), findsWidgets);

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('inventory_staff'),
        overrides: [userRoleProvider.overrideWith((_) => UserRole.staff)],
        child: const MaterialApp(home: InventoryScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Edit SKU'), findsNothing);
  });

  testWidgets('DeliveriesScreen asks confirmation before deleting a delivery (BUG-10)', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [userRoleProvider.overrideWith((_) => UserRole.vendor)],
        child: const MaterialApp(home: DeliveriesScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final deleteBtn = find.byTooltip('Delete Delivery').first;
    await tester.tap(deleteBtn);
    await tester.pumpAndSettle();
    expect(find.text('Delete Delivery?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Delivery?'), findsNothing);
  });

  testWidgets('Staff dashboard scopes deliveries by staffId and labels unassigned pending orders (BUG-14)', (tester) async {
    _setPhoneViewport(tester);
    final todayKey = AppFormatters.dateKey(DateTime.now());
    final deliveries = [
      DeliveryModel(
        id: 'd_mine',
        customerId: 'c1',
        customerName: 'Alpha',
        staffId: 'staff_1',
        dateKey: todayKey,
        items: const [DeliveryItem(productId: 'jar_20l', productName: '20L Jar', delivered: 3, emptyReturned: 1, rate: 30)],
        amountPaid: 0,
        paymentMode: PaymentMode.credit,
        timestamp: 1000,
      ),
      DeliveryModel(
        id: 'd_other',
        customerId: 'c2',
        customerName: 'Beta',
        staffId: 'staff_2',
        dateKey: todayKey,
        items: const [DeliveryItem(productId: 'jar_20l', productName: '20L Jar', delivered: 9, emptyReturned: 9, rate: 30)],
        amountPaid: 0,
        paymentMode: PaymentMode.credit,
        timestamp: 2000,
      ),
    ];
    const orders = [
      OrderModel(
        id: 'o_unassigned',
        customerId: 'c3',
        customerName: 'Gamma',
        customerPhone: '9876543210',
        productId: 'jar_20l',
        productName: '20L Jar',
        quantity: 2,
        status: OrderStatus.pending,
        assignedStaffId: '',
        scheduledAt: 1000,
        createdAt: 1000,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userRoleProvider.overrideWith((_) => UserRole.staff),
          currentRefIdProvider.overrideWith((_) => 'staff_1'),
          deliveriesProvider.overrideWith((_) async => deliveries),
          ordersProvider.overrideWith((_) async => orders),
        ],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unassigned Pending Orders'), findsOneWidget);
    expect(find.text('Unassigned • Waiting for pickup'), findsOneWidget);
  });

  testWidgets('QuickDeliverySheet applies prefill quantities for order fulfillment (BUG-15)', (tester) async {
    _setPhoneViewport(tester);
    const customer = CustomerModel(
      id: 'cust_ord',
      name: 'Order Customer',
      phone: '9876543210',
      address: 'Road',
      qrCodeId: 'WF-ord',
      customRates: {'jar_20l': 30.0},
    );
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: QuickDeliverySheet(
              customer: customer,
              initialProductId: 'jar_20l',
              initialDelivered: 5,
              initialReturned: 0,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('5'), findsOneWidget);
    expect(find.textContaining('Bill Total: ₹150'), findsOneWidget);
  });

  testWidgets('CustomerDetailScreen hides Delete from Staff and confirms for Vendor (BUG-11)', (tester) async {
    _setPhoneViewport(tester);
    const customer = CustomerModel(
      id: 'cust_del',
      name: 'Delete Check Customer',
      phone: '9876543210',
      address: 'Main Road',
      qrCodeId: 'WF-del',
    );

    // Staff view: no Delete Customer icon
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('cust_detail_staff'),
        overrides: [
          userRoleProvider.overrideWith((_) => UserRole.staff),
          customersProvider.overrideWith((_) async => const [customer]),
          deliveriesProvider.overrideWith((_) async => const []),
        ],
        child: const MaterialApp(home: CustomerDetailScreen(customerId: 'cust_del')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Delete Customer'), findsNothing);
    expect(find.byTooltip('Edit Customer'), findsOneWidget);

    // Vendor view: shows Delete Customer icon and confirmation dialog
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('cust_detail_vendor'),
        overrides: [
          userRoleProvider.overrideWith((_) => UserRole.vendor),
          customersProvider.overrideWith((_) async => const [customer]),
          deliveriesProvider.overrideWith((_) async => const []),
        ],
        child: const MaterialApp(home: CustomerDetailScreen(customerId: 'cust_del')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete Customer'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Customer?'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('StaffScreen asks confirmation before deleting staff (BUG-11)', (tester) async {
    _setPhoneViewport(tester);
    const staff = StaffModel(
      id: 'staff_del',
      name: 'Ravi Kumar',
      phone: '9876543210',
      role: 'delivery',
    );
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('staff_delete_confirm'),
        overrides: [
          userRoleProvider.overrideWith((_) => UserRole.vendor),
          staffProvider.overrideWith((_) async => const [staff]),
          deliveriesProvider.overrideWith((_) async => const []),
        ],
        child: const MaterialApp(home: StaffScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete Staff'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Staff?'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('BillingScreen asks confirmation before deleting bill (BUG-11)', (tester) async {
    _setPhoneViewport(tester);
    const bill = BillModel(
      id: 'bill_del',
      customerId: 'c1',
      customerName: 'Ramesh',
      periodStart: '2026-12-01',
      periodEnd: '2026-12-18',
      totalAmount: 300,
      paidAmount: 0,
      status: BillStatus.unpaid,
      createdAt: 1000,
    );
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('bill_delete_confirm'),
        overrides: [
          userRoleProvider.overrideWith((_) => UserRole.vendor),
          billsProvider.overrideWith((_) async => const [bill]),
          customersProvider.overrideWith((_) async => const []),
        ],
        child: const MaterialApp(home: BillingScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete Bill'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Bill?'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('AuthScreen renders cleanly at 1.3x text scale without clipping (BUG-21)', (tester) async {
    _setPhoneViewport(tester);
    await tester.pumpWidget(
      const ProviderScope(
        key: ValueKey('auth_scale_13'),
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: AuthScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Staff / Customer'), findsOneWidget);
    expect(find.text('Plant Owner (Vendor)'), findsOneWidget);
    await tester.tap(find.text('Plant Owner (Vendor)'));
    await tester.pumpAndSettle();
    expect(find.text('Email Address'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DeliveriesScreen Quick Delivery dialog filters customers live (BUG-20)', (tester) async {
    _setPhoneViewport(tester);
    const customers = [
      CustomerModel(id: 'c1', name: 'Ramesh Kirana', phone: '9876543210', address: 'Main', qrCodeId: 'q1'),
      CustomerModel(id: 'c2', name: 'Sita Dairy', phone: '9123456789', address: 'Camp', qrCodeId: 'q2'),
    ];
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('delivery_search_dialog'),
        overrides: [
          userRoleProvider.overrideWith((_) => UserRole.vendor),
          customersProvider.overrideWith((_) async => customers),
          deliveriesProvider.overrideWith((_) async => const []),
        ],
        child: const MaterialApp(home: DeliveriesScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quick Delivery'));
    await tester.pumpAndSettle();
    expect(find.text('Ramesh Kirana'), findsOneWidget);
    expect(find.text('Sita Dairy'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '9123');
    await tester.pumpAndSettle();
    expect(find.text('Ramesh Kirana'), findsNothing);
    expect(find.text('Sita Dairy'), findsOneWidget);
  });

  testWidgets('InventoryScreen Edit SKU dialog saves without disposal crash and updates In Use (BUG-E0-1, BUG-E0-2)', (tester) async {
    _setPhoneViewport(tester);
    final repo = DemoWaterRepository();
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('inventory_edit_sku_e0'),
        overrides: [
          userRoleProvider.overrideWith((_) => UserRole.vendor),
          waterRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: InventoryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Edit SKU').first);
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(4));
    await tester.enterText(fields.at(0), '35');
    await tester.enterText(fields.at(1), '150');
    await tester.enterText(fields.at(2), '12');
    await tester.enterText(fields.at(3), '3');

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final updated = (await repo.getProducts()).first;
    expect(updated.unitPrice, 35.0);
    expect(updated.stockTotal, 150);
    expect(updated.stockInUse, 12);
    expect(updated.stockDamaged, 3);
    expect(find.textContaining('Total: 150 • In Use: 12 • Damaged: 3'), findsOneWidget);
  });

  testWidgets('InventoryScreen Load and Unload Vehicle dialogs save without disposal crash (BUG-E0-1, BUG-09)', (tester) async {
    _setPhoneViewport(tester);
    final repo = DemoWaterRepository();
    final initialInUse = (await repo.getProducts()).first.stockInUse;
    final initialLoads = (await repo.getVehicleLoads()).length;

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('inventory_vehicle_load_e0'),
        overrides: [
          userRoleProvider.overrideWith((_) => UserRole.vendor),
          waterRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: InventoryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Load Vehicle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '15');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Unload Vehicle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '5');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final afterLoads = await repo.getVehicleLoads();
    expect(afterLoads.length, initialLoads + 2);
    expect((await repo.getProducts()).first.stockInUse, initialInUse);
  });

  testWidgets('AppBlockedScreen Sign Out works inside GoRouter without No GoRouter found crash (V9-E1a)', (tester) async {
    _setPhoneViewport(tester);
    SharedPreferences.setMockInitialValues({});
    final router = GoRouter(
      initialLocation: '/app-blocked?reason=maintenance',
      routes: [
        GoRoute(
          path: '/app-blocked',
          builder: (_, state) => AppBlockedScreen(
            reason: state.uri.queryParameters['reason'] ?? 'maintenance',
          ),
        ),
        GoRoute(
          path: '/auth',
          builder: (_, __) => const Scaffold(body: Text('Auth Destination')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('app_blocked_signout_router'),
        overrides: [
          isAuthenticatedProvider.overrideWith((_) => true),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Under Maintenance'), findsOneWidget);

    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Auth Destination'), findsOneWidget);
  });

  testWidgets('SubscriptionLockedScreen handles deleted/missing vendor via getVendorOrNull (V9-E1a)', (tester) async {
    _setPhoneViewport(tester);
    SharedPreferences.setMockInitialValues({});
    final missingVendorRepo = _MissingVendorDemoRepo();
    final container = ProviderContainer(
      overrides: [
        waterRepositoryProvider.overrideWith((_) => missingVendorRepo),
        userRoleProvider.overrideWith((_) => UserRole.vendor),
        subscriptionActiveProvider.overrideWith((_) => false),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SubscriptionLockedScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Plant Account Not Found'), findsOneWidget);
    expect(find.text('Pay ₹999 via UPI'), findsNothing);

    final checkBtn = find.text('Check Renewal Status');
    await tester.ensureVisible(checkBtn);
    await tester.pumpAndSettle();
    await tester.tap(checkBtn);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(container.read(subscriptionActiveProvider), isFalse);
    expect(find.text('Plant Account Not Found'), findsOneWidget);
    expect(find.text('Pay ₹999 via UPI'), findsNothing);
  });

  testWidgets('SubscriptionLockedScreen hides UPI payment cards when vendor is blocked by Admin', (tester) async {
    _setPhoneViewport(tester);
    SharedPreferences.setMockInitialValues({});
    final blockedRepo = _AdminBlockedVendorDemoRepo();
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('sub_locked_admin_blocked'),
        overrides: [
          waterRepositoryProvider.overrideWith((_) => blockedRepo),
          userRoleProvider.overrideWith((_) => UserRole.vendor),
          subscriptionActiveProvider.overrideWith((_) => false),
        ],
        child: const MaterialApp(home: SubscriptionLockedScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Account Suspended by Admin'), findsOneWidget);
    expect(find.text('Contact Support on WhatsApp'), findsOneWidget);
    expect(find.text('Pay ₹999 via UPI'), findsNothing);
    expect(find.text('Pay ₹1,999 via UPI'), findsNothing);
  });

  testWidgets('OrderAlarmScreen Later keeps order pending and Accept Order pops cleanly without crash', (tester) async {
    _setPhoneViewport(tester);
    final repo = DemoWaterRepository();
    for (final existing in List<OrderModel>.from(await repo.getOrders())) {
      await repo.deleteOrder(existing.id);
    }
    const order = OrderModel(
      id: 'ord_alarm_1',
      customerId: 'c1',
      customerName: 'Anju',
      customerPhone: '9876543210',
      productId: 'jar_20l',
      productName: '20L Camper Bottle',
      quantity: 10,
      status: OrderStatus.pending,
      scheduledAt: 1000,
      createdAt: 1000,
    );
    await repo.saveOrder(order);

    final router = GoRouter(
      initialLocation: '/orders',
      routes: [
        GoRoute(
          path: '/orders',
          builder: (_, __) => const OrdersScreen(),
        ),
        GoRoute(
          path: '/alarm/:orderId',
          builder: (_, state) => OrderAlarmScreen(
            orderId: state.pathParameters['orderId'] ?? '',
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('order_alarm_pop_test'),
        overrides: [
          waterRepositoryProvider.overrideWith((_) => repo),
          userRoleProvider.overrideWith((_) => UserRole.vendor),
          alarmScreenChannelProvider.overrideWithValue(_FakeAlarmScreenChannel()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    // Open the alarm screen and tap Later: alarm closes, order stays pending.
    router.push('/alarm/ord_alarm_1');
    await tester.pumpAndSettle();
    expect(find.text('INCOMING WATER ORDER'), findsOneWidget);

    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final stillPending = (await repo.getOrders()).firstWhere((o) => o.id == 'ord_alarm_1');
    expect(stillPending.status, OrderStatus.pending);

    // Open it again and tap Accept Order.
    router.push('/alarm/ord_alarm_1');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accept Order'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final accepted = (await repo.getOrders()).firstWhere((o) => o.id == 'ord_alarm_1');
    expect(accepted.status, OrderStatus.accepted);
  });

  testWidgets('OrderAlarmScreen for a deleted order shows Close only and never creates a ghost order', (tester) async {
    _setPhoneViewport(tester);
    final repo = DemoWaterRepository();
    for (final existing in List<OrderModel>.from(await repo.getOrders())) {
      await repo.deleteOrder(existing.id);
    }

    final router = GoRouter(
      initialLocation: '/orders',
      routes: [
        GoRoute(path: '/orders', builder: (_, __) => const OrdersScreen()),
        GoRoute(
          path: '/alarm/:orderId',
          builder: (_, state) => OrderAlarmScreen(
            orderId: state.pathParameters['orderId'] ?? '',
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('order_alarm_missing_test'),
        overrides: [
          waterRepositoryProvider.overrideWith((_) => repo),
          userRoleProvider.overrideWith((_) => UserRole.vendor),
          alarmScreenChannelProvider.overrideWithValue(_FakeAlarmScreenChannel()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    router.push('/alarm/ghost_1');
    await tester.pumpAndSettle();
    expect(find.text('Order not found'), findsOneWidget);
    expect(find.text('Accept Order'), findsNothing);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect((await repo.getOrders()).any((o) => o.id == 'ghost_1'), isFalse);
  });

  testWidgets('OrdersScreen hides alarm icon on delivered orders and confirms Delete Order for vendor only', (tester) async {
    _setPhoneViewport(tester);
    final repo = DemoWaterRepository();
    for (final existing in List<OrderModel>.from(await repo.getOrders())) {
      await repo.deleteOrder(existing.id);
    }
    const deliveredOrder = OrderModel(
      id: 'ord_done_1',
      customerId: 'c1',
      customerName: 'Anju',
      customerPhone: '9876543210',
      productId: 'jar_20l',
      productName: '20L Camper Bottle',
      quantity: 10,
      status: OrderStatus.delivered,
      scheduledAt: 1000,
      createdAt: 1000,
    );
    await repo.saveOrder(deliveredOrder);

    // Staff cannot delete orders and delivered order has no alarm icon
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('orders_cleanup_staff'),
        overrides: [
          waterRepositoryProvider.overrideWith((_) => repo),
          userRoleProvider.overrideWith((_) => UserRole.staff),
        ],
        child: const MaterialApp(home: OrdersScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Preview Full-Screen Alarm'), findsNothing);
    expect(find.byTooltip('Delete Order'), findsNothing);

    // Vendor sees Delete Order button with confirmation and can delete
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('orders_cleanup_vendor'),
        overrides: [
          waterRepositoryProvider.overrideWith((_) => repo),
          userRoleProvider.overrideWith((_) => UserRole.vendor),
        ],
        child: const MaterialApp(home: OrdersScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Preview Full-Screen Alarm'), findsNothing);
    expect(find.byTooltip('Delete Order'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete Order'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Order?'), findsOneWidget);

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(await repo.getOrders(), isEmpty);
  });
}

class _MissingVendorDemoRepo extends DemoWaterRepository {
  @override
  Future<VendorModel?> getVendorOrNull() async => null;
}

class _AdminBlockedVendorDemoRepo extends DemoWaterRepository {
  @override
  Future<VendorModel?> getVendorOrNull() async {
    final v = await super.getVendor();
    return v.copyWith(isActive: false);
  }
}

class _FakeAlarmScreenChannel extends AlarmScreenChannel {
  @override
  Future<bool> showOnLock(bool on) async => true;

  @override
  Future<bool> unlock() async => true;
}
