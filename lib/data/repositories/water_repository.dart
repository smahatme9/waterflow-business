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
import '../models/user_profile_model.dart';
import '../models/vehicle_load_model.dart';
import '../models/vendor_model.dart';

abstract class WaterRepository {
  String get vendorId;

  // Auth / SaaS / Admin methods
  Future<bool> isAdmin(String uid);
  Future<UserProfileModel?> getUserProfile(String uid);
  Future<void> saveUserProfile(UserProfileModel profile);
  Future<bool> isPhoneUsedForTrial(String normalizedPhone);
  Future<void> claimTrialPhone(String normalizedPhone);
  Future<AppConfigModel> getAppConfig();
  Future<void> saveAppConfig(AppConfigModel config);
  Future<List<VendorModel>> getAllVendors();
  Future<void> saveVendorById(VendorModel vendor);
  Future<void> deleteVendor(String targetVendorId);
  Future<VendorModel?> findVendorByPlantCode(String plantCode);

  Future<VendorModel> getVendor();
  Future<void> saveVendor(VendorModel vendor);

  Future<List<ProductModel>> getProducts();
  Future<void> saveProduct(ProductModel product);

  Future<List<GroupModel>> getGroups();
  Future<void> saveGroup(GroupModel group);
  Future<void> deleteGroup(String groupId);

  Future<List<StaffModel>> getStaff();
  Future<void> saveStaff(StaffModel staff);
  Future<void> deleteStaff(String staffId);

  Future<List<CustomerModel>> getCustomers();
  Future<void> saveCustomer(CustomerModel customer);
  Future<void> deleteCustomer(String customerId);

  Future<List<DeliveryModel>> getDeliveries({String? dateKey, String? customerId});
  Future<void> recordDelivery(DeliveryModel delivery);
  Future<void> deleteDelivery(DeliveryModel delivery);

  Future<List<OrderModel>> getOrders();
  Future<void> saveOrder(OrderModel order);
  Future<void> updateOrderStatus(String orderId, OrderStatus status, {String? staffId});

  Future<List<BillModel>> getBills();
  Future<void> saveBill(BillModel bill);
  Future<void> deleteBill(String billId);

  Future<List<ExpenseModel>> getExpenses();
  Future<void> saveExpense(ExpenseModel expense);
  Future<void> deleteExpense(String expenseId);

  Future<List<MaintenanceModel>> getMaintenanceLogs();
  Future<void> saveMaintenance(MaintenanceModel log);
  Future<void> deleteMaintenance(String logId);

  Future<List<VehicleLoadModel>> getVehicleLoads();
  Future<void> saveVehicleLoad(VehicleLoadModel load);
}
