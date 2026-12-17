class VendorModel {
  final String id;
  final String businessName;
  final String ownerName;
  final String phone;
  final String email;
  final String plantCode;
  final String upiId;
  final String address;
  final String state;
  final String city;
  final double lat;
  final double lng;
  final String subscriptionStatus;
  final String plan; // 'trial' | 'plan_4m' | 'plan_12m'
  final bool isActive;
  final int startedAt;
  final int expiresAt;
  final int createdAt;

  const VendorModel({
    required this.id,
    required this.businessName,
    required this.ownerName,
    required this.phone,
    this.email = '',
    this.plantCode = '',
    required this.upiId,
    required this.address,
    required this.state,
    required this.city,
    this.lat = 20.7453,
    this.lng = 78.6022,
    this.subscriptionStatus = 'active',
    this.plan = 'trial',
    this.isActive = true,
    this.startedAt = 0,
    this.expiresAt = 0,
    required this.createdAt,
  });

  bool get isExpired {
    if (expiresAt <= 0) return false;
    return DateTime.now().millisecondsSinceEpoch > expiresAt;
  }

  bool get isSubscriptionValid => isActive && !isExpired;

  bool isSubscriptionActiveAt(int nowMs) => isActive && (expiresAt <= 0 || nowMs <= expiresAt);

  int get daysRemaining {
    if (expiresAt <= 0) return 0;
    final diffMs = expiresAt - DateTime.now().millisecondsSinceEpoch;
    if (diffMs <= 0) return 0;
    return (diffMs / Duration.millisecondsPerDay).ceil();
  }

  String get planLabel {
    switch (plan) {
      case 'plan_4m':
        return '4 Months (₹999)';
      case 'plan_12m':
        return '12 Months (₹1,999)';
      default:
        return '1 Month Trial';
    }
  }

  String get statusLabel {
    if (!isActive) return 'Blocked';
    if (isExpired) return 'Expired';
    if (plan == 'trial') return 'Trial';
    return 'Active';
  }

  VendorModel copyWith({
    String? businessName,
    String? ownerName,
    String? phone,
    String? email,
    String? plantCode,
    String? upiId,
    String? address,
    String? state,
    String? city,
    double? lat,
    double? lng,
    String? subscriptionStatus,
    String? plan,
    bool? isActive,
    int? startedAt,
    int? expiresAt,
  }) {
    return VendorModel(
      id: id,
      businessName: businessName ?? this.businessName,
      ownerName: ownerName ?? this.ownerName,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      plantCode: plantCode ?? this.plantCode,
      upiId: upiId ?? this.upiId,
      address: address ?? this.address,
      state: state ?? this.state,
      city: city ?? this.city,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      subscriptionStatus: subscriptionStatus ?? this.subscriptionStatus,
      plan: plan ?? this.plan,
      isActive: isActive ?? this.isActive,
      startedAt: startedAt ?? this.startedAt,
      expiresAt: expiresAt ?? this.expiresAt,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'businessName': businessName,
        'ownerName': ownerName,
        'phone': phone,
        'email': email,
        'plantCode': plantCode,
        'upiId': upiId,
        'address': address,
        'state': state,
        'city': city,
        'lat': lat,
        'lng': lng,
        'subscriptionStatus': subscriptionStatus,
        'plan': plan,
        'isActive': isActive,
        'startedAt': startedAt,
        'expiresAt': expiresAt,
        'createdAt': createdAt,
      };

  factory VendorModel.fromJson(String id, Map<dynamic, dynamic> json) {
    final created = (json['createdAt'] as num?)?.toInt() ?? 0;
    final defaultExpires = created > 0
        ? created + const Duration(days: 30).inMilliseconds
        : DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch;
    return VendorModel(
      id: id,
      businessName: (json['businessName'] ?? '').toString(),
      ownerName: (json['ownerName'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      plantCode: (json['plantCode'] ?? '').toString(),
      upiId: (json['upiId'] ?? '').toString(),
      address: (json['address'] ?? '').toString(),
      state: (json['state'] ?? 'Maharashtra').toString(),
      city: (json['city'] ?? 'Amravati').toString(),
      lat: (json['lat'] as num?)?.toDouble() ?? 20.7453,
      lng: (json['lng'] as num?)?.toDouble() ?? 78.6022,
      subscriptionStatus: (json['subscriptionStatus'] ?? 'active').toString(),
      plan: (json['plan'] ?? 'trial').toString(),
      isActive: (json['isActive'] as bool?) ?? true,
      startedAt: (json['startedAt'] as num?)?.toInt() ?? created,
      expiresAt: (json['expiresAt'] as num?)?.toInt() ?? defaultExpires,
      createdAt: created,
    );
  }
}
