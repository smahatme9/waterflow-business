import 'enums.dart';

class AppUserModel {
  final String uid;
  final UserRole role;
  final String vendorId;
  final String refId;
  final String phone;
  final bool active;

  const AppUserModel({
    required this.uid,
    required this.role,
    required this.vendorId,
    this.refId = '',
    this.phone = '',
    this.active = true,
  });

  AppUserModel copyWith({
    UserRole? role,
    String? vendorId,
    String? refId,
    String? phone,
    bool? active,
  }) {
    return AppUserModel(
      uid: uid,
      role: role ?? this.role,
      vendorId: vendorId ?? this.vendorId,
      refId: refId ?? this.refId,
      phone: phone ?? this.phone,
      active: active ?? this.active,
    );
  }

  Map<String, dynamic> toJson() => {
        'role': role.key,
        'vendorId': vendorId,
        'refId': refId,
        'phone': phone,
        'active': active,
      };

  factory AppUserModel.fromJson(String uid, Map<dynamic, dynamic> json) => AppUserModel(
        uid: uid,
        role: UserRole.fromKey(json['role']?.toString()),
        vendorId: (json['vendorId'] ?? '').toString(),
        refId: (json['refId'] ?? '').toString(),
        phone: (json['phone'] ?? '').toString(),
        active: (json['active'] as bool?) ?? true,
      );
}
