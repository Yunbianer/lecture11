import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../models/book.dart';

/// 业务异常：把「请求失败」和「代码 bug」区分开，
/// 这样 UI 层能拿到给人看的中文文案，而不是一堆 StackTrace。
class AppException implements Exception {
  const AppException(this.message, {this.statusCode});

  /// 面向用户的中文提示
  final String message;

  /// HTTP 状态码，本地模拟时用来表示「非 200」
  final int? statusCode;

  @override
  String toString() =>
      statusCode == null ? message : '$message（状态码 $statusCode）';
}

/// 图书数据源。
///
/// 课堂环境没有后端，所以把 assets/books.json 当成「服务器返回的 JSON」来读，
/// 请求流程与真实网络请求完全一致：
///
///   请求五要素 = 1) 请求地址/资源  2) 请求方法 3) 请求参数  4) 超时时间  5) 响应处理
///
/// 真实项目里只需把 [_readPayload] 换成下面这段，其余逻辑一行都不用改：
///
/// ```dart
/// final uri = Uri.parse('https://api.example.com/books?page=$page&pageSize=$pageSize');
/// // 1) 地址 2) 方法 GET 3) 参数在 query 里 4) 8 秒超时
/// final resp = await http.get(uri).timeout(const Duration(seconds: 8));
/// // 5) 响应处理：只有 200 才算成功，其余一律当失败抛出
/// if (resp.statusCode != 200) {
///   throw AppException('服务器返回异常', statusCode: resp.statusCode);
/// }
/// return resp.body;
/// ```
class BookApi {
  BookApi({this.assetPath = 'assets/books.json'});

  /// 本地模拟用的「接口地址」
  final String assetPath;

  /// 演示开关：置为 true 后，下一次 [fetchPage] 会抛业务异常（模拟非 200）。
  /// 请求结束后自动复位为 false，避免开关残留。
  bool failNextRequest = false;

  static const Duration _networkDelay = Duration(milliseconds: 300);

  /// 分页拉取图书，page 从 1 开始。
  Future<List<Book>> fetchPage({required int page, int pageSize = 6}) async {
    // ① 取原始响应体（真实环境：http.get(...).timeout(...)）
    final payload = await _readPayload();

    // ② 模拟网络耗时，让 FutureBuilder 的 loading 态看得见
    await Future<void>.delayed(_networkDelay);

    // ③ 模拟「服务端返回非 200」的业务失败
    if (failNextRequest) {
      failNextRequest = false;
      throw const AppException('图书服务开小差了，请稍后重试', statusCode: 500);
    }

    // ④ 解码
    final dynamic decoded = jsonDecode(payload);
    if (decoded is! List) {
      throw const AppException('返回数据格式不正确', statusCode: 200);
    }

    final all = decoded
        .whereType<Map<String, dynamic>>()
        .map(Book.fromJson)
        .toList(growable: false);

    // ⑤ 按页切片
    final start = (page - 1) * pageSize;
    if (start < 0 || start >= all.length) {
      return <Book>[];
    }
    final end = (start + pageSize).clamp(0, all.length);
    return all.sublist(start, end);
  }

  /// 读本地「服务器」数据；替换成 http 请求即可对接真实接口。
  Future<String> _readPayload() async {
    try {
      return await rootBundle.loadString(assetPath);
    } catch (_) {
      throw const AppException('数据加载失败，请检查资源是否已声明', statusCode: 0);
    }
  }
}
