import 'enums.dart';

class BillModel {
  final String id;
  final String customerId;
  final String customerName;
  final String periodStart;
  final String periodEnd;
  final double totalAmount;
  final double paidAmount;
  final String pdfStorageUrl;
  final BillStatus status;
  final int createdAt;

  const BillModel({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.periodStart,
    required this.periodEnd,
    required this.totalAmount,
    required this.paidAmount,
    this.pdfStorageUrl = '',
    required this.status,
    required this.createdAt,
  });

  double get balanceDue => (totalAmount - paidAmount).clamp(0.0, double.infinity);

  BillModel copyWith({
    double? paidAmount,
    String? pdfStorageUrl,
    BillStatus? status,
  }) {
    return BillModel(
      id: id,
      customerId: customerId,
      customerName: customerName,
      periodStart: periodStart,
      periodEnd: periodEnd,
      totalAmount: totalAmount,
      paidAmount: paidAmount ?? this.paidAmount,
      pdfStorageUrl: pdfStorageUrl ?? this.pdfStorageUrl,
      status: status ?? this.status,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerId': customerId,
        'customerName': customerName,
        'periodStart': periodStart,
        'periodEnd': periodEnd,
        'totalAmount': totalAmount,
        'paidAmount': paidAmount,
        'pdfStorageUrl': pdfStorageUrl,
        'status': status.key,
        'createdAt': createdAt,
      };

  factory BillModel.fromJson(String id, Map<dynamic, dynamic> json) => BillModel(
        id: id,
        customerId: (json['customerId'] ?? '').toString(),
        customerName: (json['customerName'] ?? '').toString(),
        periodStart: (json['periodStart'] ?? '').toString(),
        periodEnd: (json['periodEnd'] ?? '').toString(),
        totalAmount: (json['totalAmount'] as num?)?.toDouble() ?? 0.0,
        paidAmount: (json['paidAmount'] as num?)?.toDouble() ?? 0.0,
        pdfStorageUrl: (json['pdfStorageUrl'] ?? '').toString(),
        status: BillStatus.fromKey(json['status']?.toString()),
        createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      );
}
