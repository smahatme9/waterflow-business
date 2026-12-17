import 'enums.dart';

class UserProfileModel {
  final String uid;
  final UserRole role;
  final String vendorId;
  final String refId;
  final String phone;
  final bool active;

  const UserProfileModel({
    required this.uid,
    required this.role,
    required this.vendorId,
    this.refId = '',
    this.phone = '',
    this.active = true,
  });

  Map<String, dynamic> toJson() => {
        'role': role.key,
        'vendorId': vendorId,
        'refId': refId,
        'phone': phone,
        'active': active,
      };

  factory UserProfileModel.fromJson(String uid, Map<dynamic, dynamic> json) => UserProfileModel(
        uid: uid,
        role: UserRole.fromKey(json['role']?.toString()),
        vendorId: (json['vendorId'] ?? '').toString(),
        refId: (json['refId'] ?? '').toString(),
        phone: (json['phone'] ?? '').toString(),
        active: (json['active'] as bool?) ?? true,
      );
}
