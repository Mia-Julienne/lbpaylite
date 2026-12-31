import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme.dart';
import 'data/repositories/repository_providers.dart';
import 'data/repositories/money_repository.dart';
import 'dev/dev_seeder.dart';
import 'dev/preview_page.dart';
import 'features/balance/balance_screen.dart';
import 'features/history/history_screen.dart';
import 'features/pay_link/pay_link_screen.dart';
import 'features/money/money_screens.dart';
import 'features/savings/savings_screens.dart';
import 'preview_database_stub.dart'
    if (dart.library.js_interop) 'preview/database_preview.dart'
    as preview_database;

void main() {
  if (kIsWeb) {
    preview_database.configurePreviewDatabase();
  }
  final container = ProviderContainer();
  runApp(UncontrolledProviderScope(container: container, child: const MyApp()));
  if (kDebugMode && const bool.fromEnvironment('SEED')) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(DevSeeder(container.read(localDatabaseProvider)).seedIfEmpty());
    });
  }
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(container.read(moneyRepositoryProvider).resumePending());
  });
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LBPay Lite',
      theme: AppTheme.light,
      initialRoute: '/',
      routes: {
        '/': (_) => const BalanceScreen(),
        '/history': (_) => const HistoryScreen(),
        '/send': (_) => const SendMoneyScreen(),
        '/pay-link': (_) => const PayLinkScreen(),
        '/add-money': (_) => const AddMoneyScreen(),
        '/withdraw': (_) => const WithdrawScreen(),
        '/savings': (_) => const SavingsListScreen(),
        '/result': (context) => MoneyResultScreen(
          transaction:
              ModalRoute.of(context)!.settings.arguments! as MoneyTransaction,
        ),
        // TODO(release): Remove this preview route and lib/dev/preview_page.dart.
        if (kDebugMode) '/dev': (_) => const DevPreviewPage(),
      },
      onGenerateRoute: (settings) {
        if (settings.name == '/savings/new') {
          return MaterialPageRoute<void>(builder: (_) => const NewPotScreen());
        }
        final name = settings.name ?? '';
        if (name.startsWith('/savings/')) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) =>
                PotDetailScreen(potId: name.substring('/savings/'.length)),
          );
        }
        return null;
      },
    );
  }
}
