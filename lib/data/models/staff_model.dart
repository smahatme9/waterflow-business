class StaffModel {
  final String id;
  final String name;
  final String phone;
  final String role;
  final String assignedVehicle;
  final String assignedGroupId;
  final bool isActive;
  final String pin;
  final bool loginEnabled;
  final String authUid;

  const StaffModel({
    required this.id,
    required this.name,
    required this.phone,
    this.role = 'delivery',
    this.assignedVehicle = '',
    this.assignedGroupId = '',
    this.isActive = true,
    this.pin = '',
    this.loginEnabled = true,
    this.authUid = '',
  });

  StaffModel copyWith({
    String? name,
    String? phone,
    String? role,
    String? assignedVehicle,
    String? assignedGroupId,
    bool? isActive,
    String? pin,
    bool? loginEnabled,
    String? authUid,
  }) {
    return StaffModel(
      id: id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      assignedVehicle: assignedVehicle ?? this.assignedVehicle,
      assignedGroupId: assignedGroupId ?? this.assignedGroupId,
      isActive: isActive ?? this.isActive,
      pin: pin ?? this.pin,
      loginEnabled: loginEnabled ?? this.loginEnabled,
      authUid: authUid ?? this.authUid,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'role': role,
        'assignedVehicle': assignedVehicle,
        'assignedGroupId': assignedGroupId,
        'isActive': isActive,
        'pin': pin,
        'loginEnabled': loginEnabled,
        'authUid': authUid,
      };

  factory StaffModel.fromJson(String id, Map<dynamic, dynamic> json) => StaffModel(
        id: id,
        name: (json['name'] ?? '').toString(),
        phone: (json['phone'] ?? '').toString(),
        role: (json['role'] ?? 'delivery').toString(),
        assignedVehicle: (json['assignedVehicle'] ?? '').toString(),
        assignedGroupId: (json['assignedGroupId'] ?? '').toString(),
        isActive: (json['isActive'] as bool?) ?? true,
        pin: (json['pin'] ?? '').toString(),
        loginEnabled: (json['loginEnabled'] as bool?) ?? true,
        authUid: (json['authUid'] ?? '').toString(),
      );
}
