/// 图书数据模型：把 JSON 里的松散字段收敛成强类型对象，
/// 页面层只认 Book，不再碰 Map。
class Book {
  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.category,
    required this.year,
    required this.available,
  });

  final int id;
  final String title;
  final String author;
  final String category;
  final int year;
  final bool available;

  /// 解析单条 JSON。字段缺失或类型不对时给兜底值，避免一条脏数据把整页打崩。
  factory Book.fromJson(Map<String, dynamic> json) {
    return Book(
      id: json['id'] as int? ?? 0,
      title: json['title'] as String? ?? '（无书名）',
      author: json['author'] as String? ?? '（佚名）',
      category: json['category'] as String? ?? '（未分类）',
      year: json['year'] as int? ?? 0,
      available: json['available'] as bool? ?? false,
    );
  }

  /// 序列化，供本地缓存写入 shared_preferences 使用。
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'author': author,
      'category': category,
      'year': year,
      'available': available,
    };
  }

  @override
  String toString() => 'Book(id: $id, title: $title)';
}
