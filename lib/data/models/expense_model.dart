class ExpenseModel {
  final String id;
  final String title;
  final String category;
  final double amount;
  final bool isIncome;
  final int dateMs;

  const ExpenseModel({
    required this.id,
    required this.title,
    required this.category,
    required this.amount,
    this.isIncome = false,
    required this.dateMs,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category,
        'amount': amount,
        'isIncome': isIncome,
        'dateMs': dateMs,
      };

  factory ExpenseModel.fromJson(String id, Map<dynamic, dynamic> json) => ExpenseModel(
        id: id,
        title: (json['title'] ?? '').toString(),
        category: (json['category'] ?? 'General').toString(),
        amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
        isIncome: (json['isIncome'] as bool?) ?? false,
        dateMs: (json['dateMs'] as num?)?.toInt() ?? 0,
      );
}
