import 'package:flutter/material.dart';

import '../models/book.dart';
import '../services/book_api.dart';
import '../services/cache_service.dart';

/// 图书列表页：FutureBuilder 三态 + 下拉刷新 + 触底分页 + 缓存先旧后新
class BookListPage extends StatefulWidget {
  const BookListPage({super.key});

  @override
  State<BookListPage> createState() => _BookListPageState();
}

class _BookListPageState extends State<BookListPage> {
  static const int _pageSize = 6;

  final BookApi _api = BookApi();
  final CacheService _cache = CacheService();
  final ScrollController _scroll = ScrollController();

  /// Future 存成成员变量：只在 initState / 下拉刷新时重新赋值，
  /// 绝不在 build 里 new，否则每次重绘都会重新发请求。
  late Future<List<Book>> _firstPage;

  /// 当前渲染的数据源
  final List<Book> _books = <Book>[];

  int _page = 1;
  bool _hasMore = true;
  bool _loadingMore = false;
  bool _simulateFail = Uri.base.queryParameters['sim'] == 'error';

  /// 首屏/刷新请求进行中，期间禁止触发分页，避免数据互相覆盖
  bool _requestingFirstPage = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _firstPage = _fetchFirstPage();
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- 数据层

  /// 先旧后新：缓存命中就先渲染（秒开），再等接口返回新数据覆盖。
  Future<List<Book>> _fetchFirstPage() async {
    _requestingFirstPage = true;
    try {
      if (_books.isEmpty) {
        final cached = await _cache.loadCache();
        if (cached.isNotEmpty && mounted && _books.isEmpty) {
          setState(() {
            _books
              ..clear()
              ..addAll(cached);
          });
        }
      }

      _api.failNextRequest = _simulateFail;
      final books = await _api.fetchPage(page: 1, pageSize: _pageSize);
      if (!mounted) return books;
      setState(() {
        _books
          ..clear()
          ..addAll(books);
        _page = 1;
        _hasMore = books.length >= _pageSize;
      });
      // 只缓存成功的结果
      await _cache.saveCache(books);
      return books;
    } catch (e) {
      // 有旧数据时不清屏，只弹提示；没有旧数据时抛给 FutureBuilder 显示错误态
      if (mounted && _books.isNotEmpty) {
        _showError(e);
      }
      rethrow;
    } finally {
      _requestingFirstPage = false;
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _firstPage = _fetchFirstPage();
    });
    try {
      await _firstPage;
    } catch (_) {
      // 错误已由 FutureBuilder / SnackBar 呈现
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - 24) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _requestingFirstPage) return;
    setState(() => _loadingMore = true);
    final nextPage = _page + 1;
    try {
      _api.failNextRequest = _simulateFail;
      final books = await _api.fetchPage(page: nextPage, pageSize: _pageSize);
      if (!mounted) return;
      setState(() {
        _books.addAll(books);
        _page = nextPage;
        _hasMore = books.length >= _pageSize;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        // 失败就停止触底加载，避免滚动到底部反复请求
        _hasMore = false;
      });
      _showError(e, prefix: '加载更多失败');
    }
  }

  void _showError(Object error, {String prefix = '加载失败'}) {
    final message = error is AppException ? error.message : '网络异常，请稍后重试';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$prefix：$message')));
  }

  void _openDetail(Book book) {
    Navigator.pushNamed(context, '/detail', arguments: book);
  }

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('图书列表'),
        actions: [
          TextButton.icon(
            onPressed: () {
              setState(() => _simulateFail = !_simulateFail);
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(_simulateFail ? '下一次请求将返回 500' : '已恢复正常请求'),
                    duration: const Duration(milliseconds: 1200),
                  ),
                );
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
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<List<Book>>(
          future: _firstPage,
          builder: (context, snapshot) {
            // ① 未完成：从没数据才转圈；有缓存就先渲染旧数据，顶部挂进度条
            if (snapshot.connectionState != ConnectionState.done) {
              if (_books.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }
              return Column(
                children: [
                  const LinearProgressIndicator(minHeight: 2),
                  Expanded(child: _buildList()),
                ],
              );
            }

            // ② 出错：区分 AppException 文案；有旧数据则继续展示列表
            if (snapshot.hasError) {
              if (_books.isNotEmpty) {
                return _buildList();
              }
              return _buildErrorView(snapshot.error);
            }

            // ③ 完成：空数据单独提示
            final data = snapshot.data ?? const <Book>[];
            if (data.isEmpty && _books.isEmpty) {
              return _buildEmptyView();
            }
            return _buildList();
          },
        ),
      ),
    );
  }

  Widget _buildList() {
    return ListView.builder(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      itemCount: _books.length + 1,
      itemBuilder: (context, index) {
        if (index == _books.length) return _buildFooter();
        final book = _books[index];
        return _BookCard(book: book, onTap: () => _openDetail(book));
      },
    );
  }

  Widget _buildFooter() {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (!_hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: Text(
            '—— 已经到底啦 ——',
            style: TextStyle(
              color: Theme.of(context).colorScheme.outline,
              fontSize: 12,
            ),
          ),
        ),
      );
    }
    return const SizedBox(height: 48);
  }

  Widget _buildErrorView(Object? error) {
    final isBusiness = error is AppException;
    final message = isBusiness ? error.message : '网络异常，请检查连接后重试';
    final code = isBusiness ? error.statusCode : null;
    return _scrollableCenter(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.cloud_off,
            size: 56,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 12),
          Text(
            '加载失败',
            style: Theme.of(context).textTheme.titleMedium,
          ),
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
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
            label: const Text('重试'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyView() {
    return _scrollableCenter(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.inbox_outlined,
            size: 56,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: 12),
          Text('暂无数据', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            '下拉可重新加载',
            style: TextStyle(color: Theme.of(context).colorScheme.outline),
          ),
        ],
      ),
    );
  }

  /// 让错误 / 空状态也能触发下拉刷新
  Widget _scrollableCenter(Widget child) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BookCard extends StatelessWidget {
  const _BookCard({required this.book, required this.onTap});

  final Book book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: scheme.primaryContainer,
                foregroundColor: scheme.onPrimaryContainer,
                child: Text(
                  book.id.toString(),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${book.author} · ${book.category} · ${book.year}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: scheme.outline),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _AvailableTag(available: book.available),
              const Icon(Icons.chevron_right, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class _AvailableTag extends StatelessWidget {
  const _AvailableTag({required this.available});

  final bool available;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = available ? scheme.secondaryContainer : scheme.errorContainer;
    final fg = available ? scheme.onSecondaryContainer : scheme.onErrorContainer;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        available ? '可借' : '已借出',
        style: TextStyle(fontSize: 11, color: fg),
      ),
    );
  }
}
