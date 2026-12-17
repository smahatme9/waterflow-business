class VehicleLoadModel {
  final String id;
  final String staffId;
  final String staffName;
  final String productId;
  final String productName;
  final int quantity;
  final bool isLoad;
  final int timestamp;

  const VehicleLoadModel({
    required this.id,
    required this.staffId,
    required this.staffName,
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.isLoad,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'staffId': staffId,
        'staffName': staffName,
        'productId': productId,
        'productName': productName,
        'quantity': quantity,
        'isLoad': isLoad,
        'timestamp': timestamp,
      };

  factory VehicleLoadModel.fromJson(String id, Map<dynamic, dynamic> json) => VehicleLoadModel(
        id: id,
        staffId: (json['staffId'] ?? '').toString(),
        staffName: (json['staffName'] ?? '').toString(),
        productId: (json['productId'] ?? '').toString(),
        productName: (json['productName'] ?? '').toString(),
        quantity: (json['quantity'] as num?)?.toInt() ?? 0,
        isLoad: (json['isLoad'] as bool?) ?? true,
        timestamp: (json['timestamp'] as num?)?.toInt() ?? 0,
      );
}
