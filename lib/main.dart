import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'dev/preview_page.dart';
import 'preview_database_stub.dart'
    if (dart.library.js_interop) 'preview/database_preview.dart'
    as preview_database;

void main() {
  if (kIsWeb) {
    preview_database.configurePreviewDatabase();
  }
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LBPay Lite',
      theme: AppTheme.light,
      initialRoute: kDebugMode ? '/dev' : '/',
      routes: {
        '/': (_) => const MyHomePage(),
        // TODO(release): Remove this preview route and lib/dev/preview_page.dart.
        if (kDebugMode) '/dev': (_) => const DevPreviewPage(),
      },
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key});

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  var _counter = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('LBPay Lite')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('You have pushed the button this many times:'),
            Text('$_counter', style: Theme.of(context).textTheme.headlineMedium),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => setState(() => _counter++),
        tooltip: 'Increment',
        child: const Icon(Icons.add),
      ),
    );
  }
}
