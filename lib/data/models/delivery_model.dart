import 'enums.dart';

class DeliveryItem {
  final String productId;
  final String productName;
  final int delivered;
  final int emptyReturned;
  final double rate;

  const DeliveryItem({
    required this.productId,
    required this.productName,
    required this.delivered,
    required this.emptyReturned,
    required this.rate,
  });

  double get lineTotal => delivered * rate;

  Map<String, dynamic> toJson() => {
        'productId': productId,
        'productName': productName,
        'delivered': delivered,
        'emptyReturned': emptyReturned,
        'rate': rate,
      };

  factory DeliveryItem.fromJson(Map<dynamic, dynamic> json) => DeliveryItem(
        productId: (json['productId'] ?? '').toString(),
        productName: (json['productName'] ?? '').toString(),
        delivered: (json['delivered'] as num?)?.toInt() ?? 0,
        emptyReturned: (json['emptyReturned'] as num?)?.toInt() ?? 0,
        rate: (json['rate'] as num?)?.toDouble() ?? 0.0,
      );
}

class DeliveryModel {
  final String id;
  final String customerId;
  final String customerName;
  final String staffId;
  final String dateKey;
  final List<DeliveryItem> items;
  final double amountPaid;
  final PaymentMode paymentMode;
  final double lat;
  final double lng;
  final int timestamp;

  const DeliveryModel({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.staffId,
    required this.dateKey,
    required this.items,
    required this.amountPaid,
    required this.paymentMode,
    this.lat = 0.0,
    this.lng = 0.0,
    required this.timestamp,
  });

  double get billTotal => items.fold(0.0, (sum, i) => sum + i.lineTotal);
  double get dueDelta => billTotal - amountPaid;
  int get totalDelivered => items.fold(0, (sum, i) => sum + i.delivered);
  int get totalReturned => items.fold(0, (sum, i) => sum + i.emptyReturned);

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerId': customerId,
        'customerName': customerName,
        'staffId': staffId,
        'dateKey': dateKey,
        'items': items.map((e) => e.toJson()).toList(),
        'amountPaid': amountPaid,
        'paymentMode': paymentMode.key,
        'lat': lat,
        'lng': lng,
        'timestamp': timestamp,
      };

  factory DeliveryModel.fromJson(String id, Map<dynamic, dynamic> json) {
    final rawItems = json['items'];
    final items = <DeliveryItem>[];
    if (rawItems is List) {
      for (final e in rawItems) {
        if (e is Map) {
          items.add(DeliveryItem.fromJson(e));
        }
      }
    } else if (rawItems is Map) {
      final entries = rawItems.entries.toList()
        ..sort((a, b) {
          final ai = int.tryParse(a.key.toString());
          final bi = int.tryParse(b.key.toString());
          if (ai != null && bi != null) return ai.compareTo(bi);
          return a.key.toString().compareTo(b.key.toString());
        });
      for (final entry in entries) {
        if (entry.value is Map) {
          items.add(DeliveryItem.fromJson(entry.value as Map<dynamic, dynamic>));
        }
      }
    }
    return DeliveryModel(
      id: id,
      customerId: (json['customerId'] ?? '').toString(),
      customerName: (json['customerName'] ?? '').toString(),
      staffId: (json['staffId'] ?? '').toString(),
      dateKey: (json['dateKey'] ?? '').toString(),
      items: items,
      amountPaid: (json['amountPaid'] as num?)?.toDouble() ?? 0.0,
      paymentMode: PaymentMode.fromKey(json['paymentMode']?.toString()),
      lat: (json['lat'] as num?)?.toDouble() ?? 0.0,
      lng: (json['lng'] as num?)?.toDouble() ?? 0.0,
      timestamp: (json['timestamp'] as num?)?.toInt() ?? 0,
    );
  }
}
