class VendorModel {
  final String id;
  final String businessName;
  final String ownerName;
  final String phone;
  final String upiId;
  final String address;
  final String state;
  final String city;
  final double lat;
  final double lng;
  final String subscriptionStatus;
  final int createdAt;

  const VendorModel({
    required this.id,
    required this.businessName,
    required this.ownerName,
    required this.phone,
    required this.upiId,
    required this.address,
    required this.state,
    required this.city,
    this.lat = 20.7453,
    this.lng = 78.6022,
    this.subscriptionStatus = 'active',
    required this.createdAt,
  });

  VendorModel copyWith({
    String? businessName,
    String? ownerName,
    String? phone,
    String? upiId,
    String? address,
    String? state,
    String? city,
    double? lat,
    double? lng,
    String? subscriptionStatus,
  }) {
    return VendorModel(
      id: id,
      businessName: businessName ?? this.businessName,
      ownerName: ownerName ?? this.ownerName,
      phone: phone ?? this.phone,
      upiId: upiId ?? this.upiId,
      address: address ?? this.address,
      state: state ?? this.state,
      city: city ?? this.city,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      subscriptionStatus: subscriptionStatus ?? this.subscriptionStatus,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'businessName': businessName,
        'ownerName': ownerName,
        'phone': phone,
        'upiId': upiId,
        'address': address,
        'state': state,
        'city': city,
        'lat': lat,
        'lng': lng,
        'subscriptionStatus': subscriptionStatus,
        'createdAt': createdAt,
      };

  factory VendorModel.fromJson(String id, Map<dynamic, dynamic> json) => VendorModel(
        id: id,
        businessName: (json['businessName'] ?? '').toString(),
        ownerName: (json['ownerName'] ?? '').toString(),
        phone: (json['phone'] ?? '').toString(),
        upiId: (json['upiId'] ?? '').toString(),
        address: (json['address'] ?? '').toString(),
        state: (json['state'] ?? 'Maharashtra').toString(),
        city: (json['city'] ?? 'Amravati').toString(),
        lat: (json['lat'] as num?)?.toDouble() ?? 20.7453,
        lng: (json['lng'] as num?)?.toDouble() ?? 78.6022,
        subscriptionStatus: (json['subscriptionStatus'] ?? 'active').toString(),
        createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      );
}
