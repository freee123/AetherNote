class Notebook {
  final int id;
  final int userId;
  final String name;
  final int sortOrder;

  Notebook({
    required this.id,
    required this.userId,
    required this.name,
    this.sortOrder = 0,
  });

  factory Notebook.fromJson(Map<String, dynamic> json) {
    return Notebook(
      id: json['id'] as int,
      userId: json['user_id'] as int,
      name: json['name'] as String? ?? '',
      sortOrder: json['sort_order'] as int? ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'sort_order': sortOrder,
  };
}
