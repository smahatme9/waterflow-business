class StaffModel {
  final String id;
  final String name;
  final String phone;
  final String role;
  final String assignedVehicle;
  final String assignedGroupId;
  final bool isActive;

  const StaffModel({
    required this.id,
    required this.name,
    required this.phone,
    this.role = 'delivery',
    this.assignedVehicle = '',
    this.assignedGroupId = '',
    this.isActive = true,
  });

  StaffModel copyWith({
    String? name,
    String? phone,
    String? role,
    String? assignedVehicle,
    String? assignedGroupId,
    bool? isActive,
  }) {
    return StaffModel(
      id: id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      assignedVehicle: assignedVehicle ?? this.assignedVehicle,
      assignedGroupId: assignedGroupId ?? this.assignedGroupId,
      isActive: isActive ?? this.isActive,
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
      };

  factory StaffModel.fromJson(String id, Map<dynamic, dynamic> json) => StaffModel(
        id: id,
        name: (json['name'] ?? '').toString(),
        phone: (json['phone'] ?? '').toString(),
        role: (json['role'] ?? 'delivery').toString(),
        assignedVehicle: (json['assignedVehicle'] ?? '').toString(),
        assignedGroupId: (json['assignedGroupId'] ?? '').toString(),
        isActive: (json['isActive'] as bool?) ?? true,
      );
}
