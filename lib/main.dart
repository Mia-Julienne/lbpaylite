import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app_navigation.dart';
import 'core/theme.dart';
import 'core/tokens.dart';
import 'data/repositories/repository_providers.dart';
import 'data/repositories/money_repository.dart';
import 'dev/dev_seeder.dart';
import 'dev/preview_page.dart';
import 'features/balance/balance_screen.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/register_screen.dart';
import 'features/history/history_screen.dart';
import 'features/pay_link/pay_link_screen.dart';
import 'features/money/money_screens.dart';
import 'features/savings/savings_screens.dart';
import 'preview_database_stub.dart'
    if (dart.library.js_interop) 'preview/database_preview.dart'
    as preview_database;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('en');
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
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: appNavigatorKey,
      title: 'LBPay Lite',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      initialRoute: '/',
      routes: {
        '/': (_) => const AuthGate(),
        '/register': (_) => const RegisterScreen(),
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

class AuthGate extends ConsumerStatefulWidget {
  const AuthGate({super.key});

  @override
  ConsumerState<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends ConsumerState<AuthGate> {
  String? _startedForToken;

  void _startAuthenticatedWork(String token) {
    if (_startedForToken == token) return;
    _startedForToken = token;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(syncEngineProvider).sync().catchError((_) {}));
      unawaited(
        ref.read(moneyRepositoryProvider).resumePending().catchError((_) {}),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokenState = ref.watch(authTokenProvider);
    final token = tokenState.asData?.value;
    if (token != null && token.isNotEmpty) {
      _startAuthenticatedWork(token);
      return const BalanceScreen();
    }
    if (tokenState.isLoading) {
      return const Scaffold(backgroundColor: AppTokens.background);
    }
    if (tokenState.hasError || token == null || token.isEmpty) {
      return const LoginScreen();
    }
    return const Scaffold(backgroundColor: AppTokens.background);
  }
}
