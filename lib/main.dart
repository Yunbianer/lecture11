import 'package:flutter/material.dart';

import 'pages/book_detail_page.dart';
import 'pages/book_list_page.dart';

void main() {
  runApp(const Lecture11App());
}

class Lecture11App extends StatelessWidget {
  const Lecture11App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '课堂作业11 · 图书列表',
      debugShowCheckedModeBanner: false,
      // Material 3（Flutter 3.16+ 默认开启），teal 作为配色种子
      theme: ThemeData(colorSchemeSeed: Colors.teal),
      initialRoute: '/',
      routes: <String, WidgetBuilder>{
        '/': (context) => const BookListPage(),
        '/detail': (context) => const BookDetailPage(),
      },
    );
  }
}
