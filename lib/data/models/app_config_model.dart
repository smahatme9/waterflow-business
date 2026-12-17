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
