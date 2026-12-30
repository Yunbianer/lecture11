import 'package:flutter/material.dart';

import '../models/book.dart';
import '../services/book_api.dart';

/// 图书列表页（第一阶段）：请求 + FutureBuilder 三态
class BookListPage extends StatefulWidget {
  const BookListPage({super.key});

  @override
  State<BookListPage> createState() => _BookListPageState();
}

class _BookListPageState extends State<BookListPage> {
  final BookApi _api = BookApi();

  /// Future 存成成员变量：只在 initState / 刷新时重新赋值，
  /// 绝不在 build 里 new，否则每次重绘都会重新发请求。
  late Future<List<Book>> _future;

  /// 首屏请求完成后的数据，错误态下用来判断是否需要保住旧数据
  List<Book> _books = const <Book>[];

  bool _simulateFail = false;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  Future<List<Book>> _fetch() async {
    _api.failNextRequest = _simulateFail;
    final books = await _api.fetchPage(page: 1);
    if (mounted) {
      setState(() => _books = books);
    }
    return books;
  }

  void _retry() {
    setState(() {
      _future = _fetch();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('图书列表'),
        actions: [
          TextButton.icon(
            onPressed: () {
              setState(() => _simulateFail = !_simulateFail);
            },
            icon: Icon(
              _simulateFail ? Icons.bug_report : Icons.bug_report_outlined,
              size: 18,
            ),
            label: Text(_simulateFail ? '模拟失败：开' : '模拟失败：关'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: FutureBuilder<List<Book>>(
        future: _future,
        builder: (context, snapshot) {
          // ① 未完成：转圈
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          // ② 出错：区分 AppException 文案 + 重试
          if (snapshot.hasError) {
            return _buildErrorView(snapshot.error);
          }
          // ③ 完成：空数据单独提示
          final data = snapshot.data ?? const <Book>[];
          if (data.isEmpty) {
            return const Center(child: Text('暂无数据'));
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
            itemCount: data.length,
            itemBuilder: (context, index) => _BookCard(book: data[index]),
          );
        },
      ),
    );
  }

  Widget _buildErrorView(Object? error) {
    final isBusiness = error is AppException;
    final message = isBusiness ? error.message : '网络异常，请检查连接后重试';
    final code = isBusiness ? error.statusCode : null;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.cloud_off,
            size: 56,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 12),
          Text('加载失败', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.outline),
          ),
          if (code != null) ...[
            const SizedBox(height: 4),
            Text(
              '状态码：$code',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.tonalIcon(
            onPressed: _retry,
            icon: const Icon(Icons.refresh),
            label: const Text('重试'),
          ),
        ],
      ),
    );
  }
}

class _BookCard extends StatelessWidget {
  const _BookCard({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: scheme.primaryContainer,
          foregroundColor: scheme.onPrimaryContainer,
          child: Text(book.id.toString(), style: const TextStyle(fontSize: 13)),
        ),
        title: Text(book.title),
        subtitle: Text('${book.author} · ${book.category} · ${book.year}'),
        trailing: Text(book.available ? '可借' : '已借出'),
      ),
    );
  }
}
