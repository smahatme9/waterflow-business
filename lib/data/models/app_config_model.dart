import 'enums.dart';

class AppConfigModel {
  final String upiId;
  final String supportWhatsApp;
  final int minVersionCode;
  final bool maintenanceMode;

  const AppConfigModel({
    this.upiId = '',
    this.supportWhatsApp = '',
    this.minVersionCode = 1,
    this.maintenanceMode = false,
  });

  AppConfigModel copyWith({
    String? upiId,
    String? supportWhatsApp,
    int? minVersionCode,
    bool? maintenanceMode,
  }) {
    return AppConfigModel(
      upiId: upiId ?? this.upiId,
      supportWhatsApp: supportWhatsApp ?? this.supportWhatsApp,
      minVersionCode: minVersionCode ?? this.minVersionCode,
      maintenanceMode: maintenanceMode ?? this.maintenanceMode,
    );
  }

  /// Returns `'maintenance'` or `'update'` when a non-admin user should be
  /// blocked, or `null` when access is allowed. Admin is never blocked.
  String? blockReasonFor({
    required UserRole role,
    required int currentVersionCode,
  }) {
    if (role == UserRole.admin) return null;
    if (maintenanceMode) return 'maintenance';
    if (minVersionCode > currentVersionCode) return 'update';
    return null;
  }

  Map<String, dynamic> toJson() => {
        'upiId': upiId,
        'supportWhatsApp': supportWhatsApp,
        'minVersionCode': minVersionCode,
        'maintenanceMode': maintenanceMode,
      };

  factory AppConfigModel.fromJson(Map<dynamic, dynamic> json) => AppConfigModel(
        upiId: (json['upiId'] ?? '').toString(),
        supportWhatsApp: (json['supportWhatsApp'] ?? '').toString(),
        minVersionCode: (json['minVersionCode'] as num?)?.toInt() ?? 1,
        maintenanceMode: (json['maintenanceMode'] as bool?) ?? false,
      );
}
