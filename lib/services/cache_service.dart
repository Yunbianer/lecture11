import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/book.dart';

/// 本地缓存：只负责「第一页列表」的落盘与读取。
/// 缓存的意义是让下次进入页面时先看到旧数据（先旧后新），
/// 网络回来后再用新数据覆盖。
class CacheService {
  static const String page1Key = 'books_page1';

  /// 只缓存成功的结果，失败绝不落盘，否则用户会一直看到一张破页面。
  Future<void> saveCache(List<Book> books) async {
    if (books.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonEncode(books.map((e) => e.toJson()).toList());
    await prefs.setString(page1Key, raw);
  }

  /// 读缓存；没有缓存或缓存损坏都返回空列表，由调用方决定下一步。
  Future<List<Book>> loadCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(page1Key);
    if (raw == null || raw.isEmpty) {
      return const <Book>[];
    }
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! List) return const <Book>[];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(Book.fromJson)
          .toList();
    } catch (_) {
      // 缓存格式过期（比如字段改过）就当作没有缓存
      return const <Book>[];
    }
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(page1Key);
  }
}
