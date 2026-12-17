import 'enums.dart';

class ProductModel {
  final String id;
  final String name;
  final ProductSku sku;
  final double unitPrice;
  final double depositAmount;
  final int stockTotal;
  final int stockInUse;
  final int stockDamaged;

  const ProductModel({
    required this.id,
    required this.name,
    required this.sku,
    required this.unitPrice,
    this.depositAmount = 0.0,
    this.stockTotal = 0,
    this.stockInUse = 0,
    this.stockDamaged = 0,
  });

  int get stockAvailable => (stockTotal - stockInUse - stockDamaged).clamp(0, stockTotal);

  ProductModel copyWith({
    String? name,
    double? unitPrice,
    double? depositAmount,
    int? stockTotal,
    int? stockInUse,
    int? stockDamaged,
  }) {
    return ProductModel(
      id: id,
      name: name ?? this.name,
      sku: sku,
      unitPrice: unitPrice ?? this.unitPrice,
      depositAmount: depositAmount ?? this.depositAmount,
      stockTotal: stockTotal ?? this.stockTotal,
      stockInUse: stockInUse ?? this.stockInUse,
      stockDamaged: stockDamaged ?? this.stockDamaged,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'skuType': sku.key,
        'unitPrice': unitPrice,
        'depositAmount': depositAmount,
        'stockTotal': stockTotal,
        'stockInUse': stockInUse,
        'stockDamaged': stockDamaged,
      };

  factory ProductModel.fromJson(String id, Map<dynamic, dynamic> json) {
    final sku = ProductSku.fromKey(json['skuType']?.toString());
    return ProductModel(
      id: id,
      name: (json['name'] ?? sku.label).toString(),
      sku: sku,
      unitPrice: (json['unitPrice'] as num?)?.toDouble() ?? sku.defaultPrice,
      depositAmount: (json['depositAmount'] as num?)?.toDouble() ?? sku.defaultDeposit,
      stockTotal: (json['stockTotal'] as num?)?.toInt() ?? 0,
      stockInUse: (json['stockInUse'] as num?)?.toInt() ?? 0,
      stockDamaged: (json['stockDamaged'] as num?)?.toInt() ?? 0,
    );
  }
}
