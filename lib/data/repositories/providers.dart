import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/account_provision_service.dart';
import '../../core/services/alarm_screen_channel.dart';
import '../../core/services/bill_share_channel.dart';
import '../../core/services/csv_export_service.dart';
import '../../core/services/payment_service.dart';
import '../../core/services/pdf_bill_service.dart';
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
import '../models/vehicle_load_model.dart';
import '../models/vendor_model.dart';
import 'demo_water_repository.dart';
import 'firebase_water_repository.dart';
import 'water_repository.dart';

final demoModeProvider = StateProvider<bool>((ref) => true);
final userRoleProvider = StateProvider<UserRole>((ref) => UserRole.vendor);
final activeVendorIdProvider = StateProvider<String>((ref) => SeedData.demoVendorId);
final currentRefIdProvider = StateProvider<String>((ref) => '');
final plantCodeProvider = StateProvider<String>((ref) => '');
final activePlantCodeProvider = plantCodeProvider;
final subscriptionActiveProvider = StateProvider<bool>((ref) => true);
final subscriptionExpiresAtProvider = StateProvider<int>((ref) => 0);
final isAuthenticatedProvider = StateProvider<bool>((ref) => false);
final onboardingDoneProvider = StateProvider<bool>((ref) => false);

final dataRefreshProvider = StateProvider<int>((ref) => 0);

final waterRepositoryProvider = Provider<WaterRepository>((ref) {
  final isDemo = ref.watch(demoModeProvider);
  final vendorId = ref.watch(activeVendorIdProvider);
  final role = ref.watch(userRoleProvider);
  if (isDemo) return DemoWaterRepository();
  return FirebaseWaterRepository(
    vendorId: vendorId,
    customerScopedReads: role == UserRole.customer,
  );
});

final accountProvisionServiceProvider =
    Provider<AccountProvisionService>((_) => AccountProvisionService());
final billShareChannelProvider = Provider<BillShareChannel>((_) => BillShareChannel());
final alarmScreenChannelProvider = Provider<AlarmScreenChannel>((_) => AlarmScreenChannel());
final pdfBillServiceProvider = Provider<PdfBillService>((_) => PdfBillService());
final paymentAdapterProvider = Provider<PaymentGatewayAdapter>((_) => UpiIntentPaymentAdapter());
final csvExportServiceProvider = Provider<CsvExportService>((_) => CsvExportService());

final appConfigProvider = FutureProvider<AppConfigModel>((ref) {
  ref.watch(dataRefreshProvider);
  return ref.watch(waterRepositoryProvider).getAppConfig();
});

final allVendorsProvider = FutureProvider<List<VendorModel>>((ref) {
  ref.watch(dataRefreshProvider);
  return ref.watch(waterRepositoryProvider).getAllVendors();
});

final vendorProvider = FutureProvider<VendorModel>((ref) {
  ref.watch(dataRefreshProvider);
  return ref.watch(waterRepositoryProvider).getVendor();
});

final productsProvider = FutureProvider<List<ProductModel>>((ref) {
  ref.watch(dataRefreshProvider);
  return ref.watch(waterRepositoryProvider).getProducts();
});

final groupsProvider = FutureProvider<List<GroupModel>>((ref) {
  ref.watch(dataRefreshProvider);
  return ref.watch(waterRepositoryProvider).getGroups();
});

final staffProvider = FutureProvider<List<StaffModel>>((ref) {
  ref.watch(dataRefreshProvider);
  final role = ref.watch(userRoleProvider);
  if (role == UserRole.customer) return Future.value(const []);
  return ref.watch(waterRepositoryProvider).getStaff();
});

final customersProvider = FutureProvider<List<CustomerModel>>((ref) async {
  ref.watch(dataRefreshProvider);
  final role = ref.watch(userRoleProvider);
  final refId = ref.watch(currentRefIdProvider);
  final repo = ref.watch(waterRepositoryProvider);
  if (role == UserRole.customer && refId.isNotEmpty) {
    final me = await repo.getCustomerById(refId);
    return me != null ? [me] : [];
  }
  return repo.getCustomers();
});

final deliveriesProvider = FutureProvider<List<DeliveryModel>>((ref) {
  ref.watch(dataRefreshProvider);
  final role = ref.watch(userRoleProvider);
  final refId = ref.watch(currentRefIdProvider);
  final customerFilter = (role == UserRole.customer && refId.isNotEmpty) ? refId : null;
  return ref.watch(waterRepositoryProvider).getDeliveries(customerId: customerFilter);
});

final ordersProvider = FutureProvider<List<OrderModel>>((ref) {
  ref.watch(dataRefreshProvider);
  final role = ref.watch(userRoleProvider);
  final refId = ref.watch(currentRefIdProvider);
  final customerFilter = (role == UserRole.customer && refId.isNotEmpty) ? refId : null;
  return ref.watch(waterRepositoryProvider).getOrders(customerId: customerFilter);
});

final billsProvider = FutureProvider<List<BillModel>>((ref) {
  ref.watch(dataRefreshProvider);
  final role = ref.watch(userRoleProvider);
  final refId = ref.watch(currentRefIdProvider);
  final customerFilter = (role == UserRole.customer && refId.isNotEmpty) ? refId : null;
  return ref.watch(waterRepositoryProvider).getBills(customerId: customerFilter);
});

final expensesProvider = FutureProvider<List<ExpenseModel>>((ref) {
  ref.watch(dataRefreshProvider);
  return ref.watch(waterRepositoryProvider).getExpenses();
});

final maintenanceProvider = FutureProvider<List<MaintenanceModel>>((ref) {
  ref.watch(dataRefreshProvider);
  return ref.watch(waterRepositoryProvider).getMaintenanceLogs();
});

final vehicleLoadsProvider = FutureProvider<List<VehicleLoadModel>>((ref) {
  ref.watch(dataRefreshProvider);
  return ref.watch(waterRepositoryProvider).getVehicleLoads();
});

void triggerRefresh(WidgetRef ref) {
  ref.read(dataRefreshProvider.notifier).state++;
}
