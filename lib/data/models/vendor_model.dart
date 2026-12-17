class VendorModel {
  final String id;
  final String businessName;
  final String ownerName;
  final String phone;
  final String email;
  final String upiId;
  final String address;
  final String state;
  final String city;
  final double lat;
  final double lng;
  final String plantCode;
  final String plan; // 'trial' | 'plan_4m' | 'plan_12m'
  final bool isActive;
  final int startedAt;
  final int expiresAt;
  final String subscriptionStatus;
  final int createdAt;

  const VendorModel({
    required this.id,
    required this.businessName,
    required this.ownerName,
    required this.phone,
    this.email = '',
    required this.upiId,
    required this.address,
    required this.state,
    required this.city,
    this.lat = 20.7453,
    this.lng = 78.6022,
    this.plantCode = '',
    this.plan = 'trial',
    this.isActive = true,
    this.startedAt = 0,
    this.expiresAt = 0,
    this.subscriptionStatus = 'active',
    required this.createdAt,
  });

  bool isExpiredAt(int nowMs) {
    if (expiresAt <= 0) return false;
    return expiresAt <= nowMs;
  }

  bool isSubscriptionActiveAt(int nowMs) {
    if (!isActive) return false;
    if (expiresAt <= 0) return true;
    return expiresAt > nowMs;
  }

  int daysRemainingAt(int nowMs) {
    if (expiresAt <= 0) return 999;
    final diffMs = expiresAt - nowMs;
    if (diffMs <= 0) return 0;
    return (diffMs / Duration.millisecondsPerDay).ceil();
  }

  bool isExpiringSoonAt(int nowMs, {int thresholdDays = 7}) {
    if (!isSubscriptionActiveAt(nowMs)) return false;
    final days = daysRemainingAt(nowMs);
    return days > 0 && days <= thresholdDays;
  }

  String statusLabelAt(int nowMs) {
    if (!isActive) return 'Blocked';
    if (isExpiredAt(nowMs)) return 'Expired';
    if (plan == 'trial') return 'Trial';
    return 'Active';
  }

  VendorModel copyWith({
    String? businessName,
    String? ownerName,
    String? phone,
    String? email,
    String? upiId,
    String? address,
    String? state,
    String? city,
    double? lat,
    double? lng,
    String? plantCode,
    String? plan,
    bool? isActive,
    int? startedAt,
    int? expiresAt,
    String? subscriptionStatus,
  }) {
    return VendorModel(
      id: id,
      businessName: businessName ?? this.businessName,
      ownerName: ownerName ?? this.ownerName,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      upiId: upiId ?? this.upiId,
      address: address ?? this.address,
      state: state ?? this.state,
      city: city ?? this.city,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      plantCode: plantCode ?? this.plantCode,
      plan: plan ?? this.plan,
      isActive: isActive ?? this.isActive,
      startedAt: startedAt ?? this.startedAt,
      expiresAt: expiresAt ?? this.expiresAt,
      subscriptionStatus: subscriptionStatus ?? this.subscriptionStatus,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'businessName': businessName,
        'ownerName': ownerName,
        'phone': phone,
        'email': email,
        'upiId': upiId,
        'address': address,
        'state': state,
        'city': city,
        'lat': lat,
        'lng': lng,
        'plantCode': plantCode,
        'plan': plan,
        'isActive': isActive,
        'startedAt': startedAt,
        'expiresAt': expiresAt,
        'subscriptionStatus': subscriptionStatus,
        'createdAt': createdAt,
      };

  factory VendorModel.fromJson(String id, Map<dynamic, dynamic> json) => VendorModel(
        id: id,
        businessName: (json['businessName'] ?? '').toString(),
        ownerName: (json['ownerName'] ?? '').toString(),
        phone: (json['phone'] ?? '').toString(),
        email: (json['email'] ?? '').toString(),
        upiId: (json['upiId'] ?? '').toString(),
        address: (json['address'] ?? '').toString(),
        state: (json['state'] ?? 'Maharashtra').toString(),
        city: (json['city'] ?? 'Amravati').toString(),
        lat: (json['lat'] as num?)?.toDouble() ?? 20.7453,
        lng: (json['lng'] as num?)?.toDouble() ?? 78.6022,
        plantCode: (json['plantCode'] ?? '').toString(),
        plan: (json['plan'] ?? 'trial').toString(),
        isActive: (json['isActive'] as bool?) ?? true,
        startedAt: (json['startedAt'] as num?)?.toInt() ?? 0,
        expiresAt: (json['expiresAt'] as num?)?.toInt() ?? 0,
        subscriptionStatus: (json['subscriptionStatus'] ?? 'active').toString(),
        createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      );
}
