class GroupModel {
  final String id;
  final String name;
  final String area;
  final double defaultRate;
  final List<String> deliveryDays;

  const GroupModel({
    required this.id,
    required this.name,
    required this.area,
    this.defaultRate = 30.0,
    this.deliveryDays = const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'],
  });

  GroupModel copyWith({
    String? name,
    String? area,
    double? defaultRate,
    List<String>? deliveryDays,
  }) {
    return GroupModel(
      id: id,
      name: name ?? this.name,
      area: area ?? this.area,
      defaultRate: defaultRate ?? this.defaultRate,
      deliveryDays: deliveryDays ?? this.deliveryDays,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'area': area,
        'defaultRate': defaultRate,
        'deliveryDays': deliveryDays,
      };

  factory GroupModel.fromJson(String id, Map<dynamic, dynamic> json) => GroupModel(
        id: id,
        name: (json['name'] ?? '').toString(),
        area: (json['area'] ?? '').toString(),
        defaultRate: (json['defaultRate'] as num?)?.toDouble() ?? 30.0,
        deliveryDays: (json['deliveryDays'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'],
      );
}
