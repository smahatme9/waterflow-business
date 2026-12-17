import 'enums.dart';

class OrderModel {
  final String id;
  final String customerId;
  final String customerName;
  final String customerPhone;
  final String productId;
  final String productName;
  final int quantity;
  final OrderStatus status;
  final String assignedStaffId;
  final int scheduledAt;
  final int createdAt;
  final String note;

  const OrderModel({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
    required this.productId,
    required this.productName,
    required this.quantity,
    this.status = OrderStatus.pending,
    this.assignedStaffId = '',
    required this.scheduledAt,
    required this.createdAt,
    this.note = '',
  });

  OrderModel copyWith({
    OrderStatus? status,
    String? assignedStaffId,
    String? note,
  }) {
    return OrderModel(
      id: id,
      customerId: customerId,
      customerName: customerName,
      customerPhone: customerPhone,
      productId: productId,
      productName: productName,
      quantity: quantity,
      status: status ?? this.status,
      assignedStaffId: assignedStaffId ?? this.assignedStaffId,
      scheduledAt: scheduledAt,
      createdAt: createdAt,
      note: note ?? this.note,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerId': customerId,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'productId': productId,
        'productName': productName,
        'quantity': quantity,
        'status': status.key,
        'assignedStaffId': assignedStaffId,
        'scheduledAt': scheduledAt,
        'createdAt': createdAt,
        'note': note,
      };

  factory OrderModel.fromJson(String id, Map<dynamic, dynamic> json) => OrderModel(
        id: id,
        customerId: (json['customerId'] ?? '').toString(),
        customerName: (json['customerName'] ?? '').toString(),
        customerPhone: (json['customerPhone'] ?? '').toString(),
        productId: (json['productId'] ?? '').toString(),
        productName: (json['productName'] ?? '').toString(),
        quantity: (json['quantity'] as num?)?.toInt() ?? 1,
        status: OrderStatus.fromKey(json['status']?.toString()),
        assignedStaffId: (json['assignedStaffId'] ?? '').toString(),
        scheduledAt: (json['scheduledAt'] as num?)?.toInt() ?? 0,
        createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
        note: (json['note'] ?? '').toString(),
      );
}
