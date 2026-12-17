import '../../core/utils/formatters.dart';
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

class SeedData {
  SeedData._();

  static const String demoVendorId = 'vendor_demo_1';

  static VendorModel vendor() => VendorModel(
        id: demoVendorId,
        businessName: 'AquaPure Water Supply',
        ownerName: 'Rajesh Sharma',
        phone: '9876543210',
        upiId: 'aquapure@upi',
        address: 'Plot 12, MIDC Road',
        state: 'Maharashtra',
        city: 'Amravati',
        lat: 20.9374,
        lng: 77.7796,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );

  static List<ProductModel> products() => const [
        ProductModel(
          id: 'jar_20l',
          name: '20L Normal Jar',
          sku: ProductSku.jar20l,
          unitPrice: 30,
          depositAmount: 200,
          stockTotal: 250,
          stockInUse: 92,
          stockDamaged: 4,
        ),
        ProductModel(
          id: 'bottle_20l',
          name: '20L Camper Bottle',
          sku: ProductSku.bottle20l,
          unitPrice: 40,
          depositAmount: 250,
          stockTotal: 120,
          stockInUse: 35,
          stockDamaged: 2,
        ),
        ProductModel(
          id: 'bottle_2l',
          name: '2L Bottle',
          sku: ProductSku.bottle2l,
          unitPrice: 25,
          depositAmount: 0,
          stockTotal: 300,
          stockInUse: 0,
          stockDamaged: 0,
        ),
        ProductModel(
          id: 'bottle_1l',
          name: '1L Bottle',
          sku: ProductSku.bottle1l,
          unitPrice: 15,
          depositAmount: 0,
          stockTotal: 500,
          stockInUse: 0,
          stockDamaged: 0,
        ),
        ProductModel(
          id: 'bottle_500ml',
          name: '500ml Bottle',
          sku: ProductSku.bottle500ml,
          unitPrice: 10,
          depositAmount: 0,
          stockTotal: 800,
          stockInUse: 0,
          stockDamaged: 0,
        ),
        ProductModel(
          id: 'bottle_box',
          name: 'Bottle Box / Carton',
          sku: ProductSku.bottleBox,
          unitPrice: 140,
          depositAmount: 0,
          stockTotal: 100,
          stockInUse: 0,
          stockDamaged: 1,
        ),
      ];

  static List<GroupModel> groups() => const [
        GroupModel(id: 'grp_1', name: 'Morning Route A', area: 'Camp Road & Civil Lines', defaultRate: 30),
        GroupModel(id: 'grp_2', name: 'Commercial Route B', area: 'Station Road Market', defaultRate: 28),
        GroupModel(id: 'grp_3', name: 'Evening Homes', area: 'Rajapeth & Rukmini Nagar', defaultRate: 32),
      ];

  static List<StaffModel> staff() => const [
        StaffModel(
          id: 'staff_1',
          name: 'Vikram Deshmukh',
          phone: '9822001122',
          role: 'delivery',
          assignedVehicle: 'MH-27-AB-1234',
          assignedGroupId: 'grp_1',
        ),
        StaffModel(
          id: 'staff_2',
          name: 'Amit Pawar',
          phone: '9822003344',
          role: 'delivery',
          assignedVehicle: 'MH-27-CD-5678',
          assignedGroupId: 'grp_2',
        ),
      ];

  static List<CustomerModel> customers() => const [
        CustomerModel(
          id: 'cust_1',
          name: 'Suresh Kulkarni',
          phone: '9811111111',
          address: '14, Civil Lines',
          city: 'Amravati',
          state: 'Maharashtra',
          groupId: 'grp_1',
          lat: 20.9380,
          lng: 77.7810,
          qrCodeId: 'WF-cust_1',
          dueAmount: 180,
          jarBalances: {'jar_20l': 3},
        ),
        CustomerModel(
          id: 'cust_2',
          name: 'Priya Medicals',
          phone: '9822222222',
          address: 'Shop 4, Station Road',
          city: 'Amravati',
          state: 'Maharashtra',
          groupId: 'grp_2',
          lat: 20.9332,
          lng: 77.7720,
          qrCodeId: 'WF-cust_2',
          dueAmount: 420,
          jarBalances: {'jar_20l': 6, 'bottle_20l': 2},
          customRates: {'jar_20l': 28},
        ),
        CustomerModel(
          id: 'cust_3',
          name: 'Neha Joshi',
          phone: '9833333333',
          address: 'B-202, Sai Enclave',
          city: 'Amravati',
          state: 'Maharashtra',
          groupId: 'grp_3',
          lat: 20.9415,
          lng: 77.7845,
          qrCodeId: 'WF-cust_3',
          dueAmount: 0,
          jarBalances: {'jar_20l': 2},
        ),
        CustomerModel(
          id: 'cust_4',
          name: 'Hotel Shree Ganesh',
          phone: '9844444444',
          address: 'Main Chowk',
          city: 'Amravati',
          state: 'Maharashtra',
          groupId: 'grp_2',
          lat: 20.9351,
          lng: 77.7768,
          qrCodeId: 'WF-cust_4',
          dueAmount: 840,
          jarBalances: {'jar_20l': 10, 'bottle_box': 0},
          customRates: {'jar_20l': 25},
        ),
        CustomerModel(
          id: 'cust_5',
          name: 'Anil Mehta (Paused)',
          phone: '9855555555',
          address: 'Flat 3, Rajapeth',
          city: 'Amravati',
          state: 'Maharashtra',
          groupId: 'grp_3',
          lat: 20.9295,
          lng: 77.7689,
          qrCodeId: 'WF-cust_5',
          dueAmount: 60,
          isActive: false,
          jarBalances: {'jar_20l': 1},
        ),
      ];

  static List<DeliveryModel> deliveries() {
    final now = DateTime.now();
    final today = AppFormatters.dateKey(now);
    final yesterday = AppFormatters.dateKey(now.subtract(const Duration(days: 1)));
    return [
      DeliveryModel(
        id: 'del_1',
        customerId: 'cust_1',
        customerName: 'Suresh Kulkarni',
        staffId: 'staff_1',
        dateKey: today,
        items: const [
          DeliveryItem(productId: 'jar_20l', productName: '20L Normal Jar', delivered: 2, emptyReturned: 2, rate: 30),
        ],
        amountPaid: 60,
        paymentMode: PaymentMode.cash,
        timestamp: now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch,
      ),
      DeliveryModel(
        id: 'del_2',
        customerId: 'cust_2',
        customerName: 'Priya Medicals',
        staffId: 'staff_2',
        dateKey: today,
        items: const [
          DeliveryItem(productId: 'jar_20l', productName: '20L Normal Jar', delivered: 4, emptyReturned: 3, rate: 28),
        ],
        amountPaid: 112,
        paymentMode: PaymentMode.upi,
        timestamp: now.subtract(const Duration(hours: 1)).millisecondsSinceEpoch,
      ),
      DeliveryModel(
        id: 'del_3',
        customerId: 'cust_4',
        customerName: 'Hotel Shree Ganesh',
        staffId: 'staff_2',
        dateKey: yesterday,
        items: const [
          DeliveryItem(productId: 'jar_20l', productName: '20L Normal Jar', delivered: 10, emptyReturned: 8, rate: 25),
        ],
        amountPaid: 0,
        paymentMode: PaymentMode.credit,
        timestamp: now.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
      ),
    ];
  }

  static List<OrderModel> orders() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return [
      OrderModel(
        id: 'ord_1',
        customerId: 'cust_3',
        customerName: 'Neha Joshi',
        customerPhone: '9833333333',
        productId: 'jar_20l',
        productName: '20L Normal Jar',
        quantity: 2,
        status: OrderStatus.pending,
        scheduledAt: now,
        createdAt: now,
        note: 'Ring bell twice, morning delivery',
      ),
      OrderModel(
        id: 'ord_2',
        customerId: 'cust_4',
        customerName: 'Hotel Shree Ganesh',
        customerPhone: '9844444444',
        productId: 'bottle_box',
        productName: 'Bottle Box / Carton',
        quantity: 5,
        status: OrderStatus.assigned,
        assignedStaffId: 'staff_2',
        scheduledAt: now,
        createdAt: now - 3600000,
      ),
    ];
  }

  static List<BillModel> bills() {
    final now = DateTime.now();
    final start = AppFormatters.dateKey(DateTime(now.year, now.month, 1));
    final end = AppFormatters.dateKey(now);
    return [
      BillModel(
        id: 'bill_101',
        customerId: 'cust_2',
        customerName: 'Priya Medicals',
        periodStart: start,
        periodEnd: end,
        totalAmount: 1680,
        paidAmount: 1260,
        status: BillStatus.partial,
        createdAt: now.millisecondsSinceEpoch,
      ),
    ];
  }

  static List<ExpenseModel> expenses() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return [
      ExpenseModel(id: 'exp_1', title: 'Electricity Bill (RO Plant)', category: 'Utilities', amount: 4500, dateMs: now),
      ExpenseModel(id: 'exp_2', title: 'Diesel for Van MH-27-AB-1234', category: 'Fuel', amount: 1800, dateMs: now),
      ExpenseModel(id: 'exp_3', title: 'Event Supply (Wedding Order)', category: 'Bulk Order', amount: 6500, isIncome: true, dateMs: now),
    ];
  }

  static List<MaintenanceModel> maintenance() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return [
      MaintenanceModel(
        id: 'mnt_1',
        category: MaintenanceCategory.plant,
        description: 'RO Membrane & Sediment Filter Replacement',
        cost: 3200,
        dateMs: now - 86400000 * 3,
      ),
      MaintenanceModel(
        id: 'mnt_2',
        category: MaintenanceCategory.vehicle,
        description: 'Engine Oil Service (MH-27-AB-1234)',
        cost: 1450,
        dateMs: now - 86400000 * 7,
      ),
    ];
  }

  static List<VehicleLoadModel> vehicleLoads() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return [
      VehicleLoadModel(
        id: 'vl_1',
        staffId: 'staff_1',
        staffName: 'Vikram Deshmukh',
        productId: 'jar_20l',
        productName: '20L Normal Jar',
        quantity: 40,
        isLoad: true,
        timestamp: now - 14400000,
      ),
    ];
  }
}
