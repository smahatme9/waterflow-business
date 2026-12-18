class CustomerModel {
  final String id;
  final String name;
  final String phone;
  final String address;
  final String state;
  final String city;
  final String groupId;
  final double? lat;
  final double? lng;
  final String qrCodeId;
  final double dueAmount;
  final bool isActive;
  final Map<String, int> jarBalances;
  final Map<String, double> customRates;
  final String pin;
  final bool loginEnabled;
  final String authUid;

  const CustomerModel({
    required this.id,
    required this.name,
    required this.phone,
    required this.address,
    this.state = 'Maharashtra',
    this.city = 'Amravati',
    this.groupId = '',
    this.lat,
    this.lng,
    required this.qrCodeId,
    this.dueAmount = 0.0,
    this.isActive = true,
    this.jarBalances = const {},
    this.customRates = const {},
    this.pin = '',
    this.loginEnabled = true,
    this.authUid = '',
  });

  int get totalJarsInUse => jarBalances.values.fold(0, (sum, v) => sum + v);

  bool get hasLocation => lat != null && lng != null;

  CustomerModel copyWith({
    String? name,
    String? phone,
    String? address,
    String? state,
    String? city,
    String? groupId,
    double? lat,
    double? lng,
    bool clearLocation = false,
    String? qrCodeId,
    double? dueAmount,
    bool? isActive,
    Map<String, int>? jarBalances,
    Map<String, double>? customRates,
    String? pin,
    bool? loginEnabled,
    String? authUid,
  }) {
    return CustomerModel(
      id: id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      state: state ?? this.state,
      city: city ?? this.city,
      groupId: groupId ?? this.groupId,
      lat: clearLocation ? null : (lat ?? this.lat),
      lng: clearLocation ? null : (lng ?? this.lng),
      qrCodeId: qrCodeId ?? this.qrCodeId,
      dueAmount: dueAmount ?? this.dueAmount,
      isActive: isActive ?? this.isActive,
      jarBalances: jarBalances ?? this.jarBalances,
      customRates: customRates ?? this.customRates,
      pin: pin ?? this.pin,
      loginEnabled: loginEnabled ?? this.loginEnabled,
      authUid: authUid ?? this.authUid,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'address': address,
        'state': state,
        'city': city,
        'groupId': groupId,
        'lat': lat,
        'lng': lng,
        'qrCodeId': qrCodeId,
        'dueAmount': dueAmount,
        'isActive': isActive,
        'jarBalances': jarBalances,
        'customRates': customRates,
        'pin': pin,
        'loginEnabled': loginEnabled,
        'authUid': authUid,
      };

  static double? _parseNullableDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  factory CustomerModel.fromJson(String id, Map<dynamic, dynamic> json) {
    final rawBalances = json['jarBalances'] is Map
        ? json['jarBalances'] as Map<dynamic, dynamic>
        : const <dynamic, dynamic>{};
    final rawRates = json['customRates'] is Map
        ? json['customRates'] as Map<dynamic, dynamic>
        : const <dynamic, dynamic>{};
    return CustomerModel(
      id: id,
      name: (json['name'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      address: (json['address'] ?? '').toString(),
      state: (json['state'] ?? 'Maharashtra').toString(),
      city: (json['city'] ?? 'Amravati').toString(),
      groupId: (json['groupId'] ?? '').toString(),
      lat: _parseNullableDouble(json['lat']),
      lng: _parseNullableDouble(json['lng']),
      qrCodeId: (json['qrCodeId'] ?? 'WF-$id').toString(),
      dueAmount: _parseNullableDouble(json['dueAmount']) ?? 0.0,
      isActive: (json['isActive'] as bool?) ?? true,
      jarBalances: rawBalances.map(
        (k, v) => MapEntry(k.toString(), v is num ? v.toInt() : (int.tryParse('${v ?? ''}') ?? 0)),
      ),
      customRates: rawRates.map(
        (k, v) => MapEntry(k.toString(), v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0.0)),
      ),
      pin: (json['pin'] ?? '').toString(),
      loginEnabled: (json['loginEnabled'] as bool?) ?? true,
      authUid: (json['authUid'] ?? '').toString(),
    );
  }
}
