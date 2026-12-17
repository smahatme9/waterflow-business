import 'enums.dart';

class MaintenanceModel {
  final String id;
  final MaintenanceCategory category;
  final String description;
  final double cost;
  final int dateMs;

  const MaintenanceModel({
    required this.id,
    required this.category,
    required this.description,
    required this.cost,
    required this.dateMs,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category.key,
        'description': description,
        'cost': cost,
        'dateMs': dateMs,
      };

  factory MaintenanceModel.fromJson(String id, Map<dynamic, dynamic> json) => MaintenanceModel(
        id: id,
        category: MaintenanceCategory.fromKey(json['category']?.toString()),
        description: (json['description'] ?? '').toString(),
        cost: (json['cost'] as num?)?.toDouble() ?? 0.0,
        dateMs: (json['dateMs'] as num?)?.toInt() ?? 0,
      );
}
