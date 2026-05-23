class Note {
  final int id;
  final int userId;
  final int? notebookId;
  final String title;
  final String content;
  final bool isPinned;
  final DateTime createdAt;
  final DateTime updatedAt;

  Note({
    required this.id,
    required this.userId,
    this.notebookId,
    required this.title,
    required this.content,
    this.isPinned = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Note.fromJson(Map<String, dynamic> json) {
    return Note(
      id: json['id'] as int,
      userId: json['user_id'] as int,
      notebookId: json['notebook_id'] as int?,
      title: json['title'] as String? ?? '',
      content: json['content'] as String? ?? '',
      isPinned: json['is_pinned'] as bool? ?? false,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'content': content,
    if (notebookId != null) 'notebook_id': notebookId,
    'is_pinned': isPinned,
  };

  Note copyWith({
    int? id,
    int? userId,
    int? notebookId,
    String? title,
    String? content,
    bool? isPinned,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Note(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      notebookId: notebookId ?? this.notebookId,
      title: title ?? this.title,
      content: content ?? this.content,
      isPinned: isPinned ?? this.isPinned,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

// 列表摘要（不含全文）
class NoteSummary {
  final int id;
  final int userId;
  final int? notebookId;
  final String title;
  final String summary;
  final bool isPinned;
  final DateTime createdAt;
  final DateTime updatedAt;

  NoteSummary({
    required this.id,
    required this.userId,
    this.notebookId,
    required this.title,
    required this.summary,
    this.isPinned = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory NoteSummary.fromJson(Map<String, dynamic> json) {
    return NoteSummary(
      id: json['id'] as int,
      userId: json['user_id'] as int,
      notebookId: json['notebook_id'] as int?,
      title: json['title'] as String? ?? '',
      summary: json['summary'] as String? ?? '',
      isPinned: json['is_pinned'] as bool? ?? false,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? '') ?? DateTime.now(),
    );
  }
}

class NoteListData {
  final List<NoteSummary> notes;
  final int total;
  final int page;
  final int pageSize;

  NoteListData({
    required this.notes,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  factory NoteListData.fromJson(Map<String, dynamic> json) {
    return NoteListData(
      notes: (json['notes'] as List<dynamic>?)
              ?.map((e) => NoteSummary.fromJson(e as Map<String, dynamic>))
              .toList() ?? [],
      total: json['total'] as int? ?? 0,
      page: json['page'] as int? ?? 1,
      pageSize: json['page_size'] as int? ?? 20,
    );
  }

  bool get hasMore => page * pageSize < total;
}
