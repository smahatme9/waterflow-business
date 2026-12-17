import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import 'saas_service.dart';
import 'water_repository.dart';

/// Defaults to `true` only for offline widget/unit tests.
/// Production `main.dart` ALWAYS overrides this to `false`.
final demoModeProvider = StateProvider<bool>((ref) => true);
final userRoleProvider = StateProvider<UserRole>((ref) => UserRole.vendor);
final activeVendorIdProvider = StateProvider<String>((ref) => SeedData.demoVendorId);
final activeRefIdProvider = StateProvider<String>((ref) => '');
final activePlantCodeProvider = StateProvider<String>((ref) => '');
final isAuthenticatedProvider = StateProvider<bool>((ref) => false);
final onboardingDoneProvider = StateProvider<bool>((ref) => false);

/// `'active' | 'expired' | 'paused' | 'service_paused'`
final accessStatusProvider = StateProvider<String>((ref) => 'active');
final accessReasonProvider = StateProvider<String>((ref) => '');

final dataRefreshProvider = StateProvider<int>((ref) => 0);

final saasServiceProvider = Provider<SaasService>((_) => SaasService());

final appConfigProvider = FutureProvider<AppConfigModel>((ref) {
  final isDemo = ref.watch(demoModeProvider);
  if (isDemo) {
    return const AppConfigModel(
      upiId: 'waterflow@upi',
      supportWhatsApp: '919999999999',
      minVersionCode: 1,
      maintenanceMode: false,
    );
  }
  ref.watch(dataRefreshProvider);
  return ref.watch(saasServiceProvider).fetchAppConfig();
});

final waterRepositoryProvider = Provider<WaterRepository>((ref) {
  final isDemo = ref.watch(demoModeProvider);
  final vendorId = ref.watch(activeVendorIdProvider);
  if (isDemo) return DemoWaterRepository();
  return FirebaseWaterRepository(vendorId: vendorId);
});

final billShareChannelProvider = Provider<BillShareChannel>((_) => BillShareChannel());
final alarmScreenChannelProvider = Provider<AlarmScreenChannel>((_) => AlarmScreenChannel());
final pdfBillServiceProvider = Provider<PdfBillService>((_) => PdfBillService());
final paymentAdapterProvider = Provider<PaymentGatewayAdapter>((_) => UpiIntentPaymentAdapter());
final csvExportServiceProvider = Provider<CsvExportService>((_) => CsvExportService());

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
  return ref.watch(waterRepositoryProvider).getStaff();
});

final customersProvider = FutureProvider<List<CustomerModel>>((ref) {
  ref.watch(dataRefreshProvider);
  return ref.watch(waterRepositoryProvider).getCustomers();
});

final deliveriesProvider = FutureProvider<List<DeliveryModel>>((ref) {
  ref.watch(dataRefreshProvider);
  return ref.watch(waterRepositoryProvider).getDeliveries();
});

final ordersProvider = FutureProvider<List<OrderModel>>((ref) {
  ref.watch(dataRefreshProvider);
  return ref.watch(waterRepositoryProvider).getOrders();
});

final billsProvider = FutureProvider<List<BillModel>>((ref) {
  ref.watch(dataRefreshProvider);
  return ref.watch(waterRepositoryProvider).getBills();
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
