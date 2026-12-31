import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app_navigation.dart';
import 'app_shell.dart';
import 'core/theme.dart';
import 'core/tokens.dart';
import 'data/repositories/repository_providers.dart';
import 'data/repositories/money_repository.dart';
import 'dev/dev_seeder.dart';
import 'dev/preview_page.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/register_screen.dart';
import 'features/account/account_screen.dart';
import 'features/history/history_screen.dart';
import 'features/pay_link/pay_link_screen.dart';
import 'features/money/money_screens.dart';
import 'features/savings/savings_screens.dart';
import 'features/pin/app_lock_overlay.dart';
import 'features/pin/secure_screen.dart';
import 'preview_database_stub.dart'
    if (dart.library.js_interop) 'preview/database_preview.dart'
    as preview_database;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  configureSecureScreen();
  await initializeDateFormatting('en');
  if (kIsWeb) {
    preview_database.configurePreviewDatabase();
  }
  final container = ProviderContainer();
  runApp(AppProviderRoot(container: container, child: const MyApp()));
  if (kDebugMode) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final seeder = DevSeeder(container.read(localDatabaseProvider));
      if (const bool.fromEnvironment('SEED')) {
        unawaited(seeder.seedIfEmpty());
      } else {
        unawaited(seeder.removeSeedFixtures());
      }
    });
  }
}

class AppProviderRoot extends StatefulWidget {
  const AppProviderRoot({
    required this.container,
    required this.child,
    super.key,
  });

  final ProviderContainer container;
  final Widget child;

  @override
  State<AppProviderRoot> createState() => AppProviderRootState();
}

class AppProviderRootState extends State<AppProviderRoot> {
  late ProviderContainer _container = widget.container;

  @override
  void initState() {
    super.initState();
    resetAppProviderContainer = reset;
  }

  void reset() {
    final oldContainer = _container;
    setState(() => _container = ProviderContainer());
    WidgetsBinding.instance.addPostFrameCallback((_) => oldContainer.dispose());
  }

  @override
  void dispose() {
    if (resetAppProviderContainer == reset) resetAppProviderContainer = null;
    _container.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      UncontrolledProviderScope(container: _container, child: widget.child);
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
      builder: (context, child) =>
          AppLockOverlay(child: child ?? const SizedBox.shrink()),
      initialRoute: '/',
      routes: {
        '/': (_) => const AuthGate(),
        '/register': (_) => const RegisterScreen(),
        '/history': (_) => const HistoryScreen(),
        '/send': (_) => const SendMoneyScreen(),
        '/pay-link': (context) => PayLinkScreen(
          initialTab: (ModalRoute.of(context)?.settings.arguments as int?) ?? 0,
        ),
        '/add-wallet': (context) => AddWalletScreen(
          initialSelectedIndex:
              (ModalRoute.of(context)?.settings.arguments as int?) ?? 0,
        ),
        '/add-money': (_) => const AddMoneyScreen(),
        '/withdraw': (_) => const WithdrawScreen(),
        '/savings': (_) => const SavingsListScreen(),
        '/account': (_) => const AccountScreen(),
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

class _AuthGateState extends ConsumerState<AuthGate>
    with WidgetsBindingObserver {
  String? _startedForToken;
  Timer? _syncTimer;
  bool _appResumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _startAuthenticatedWork(String token) {
    if (_startedForToken == token) return;
    _syncTimer?.cancel();
    _startedForToken = token;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncNow();
      _startSyncTimer();
      unawaited(
        ref.read(moneyRepositoryProvider).resumePending().catchError((_) {}),
      );
    });
  }

  void _syncNow() {
    unawaited(ref.read(syncEngineProvider).sync().catchError((_) {}));
  }

  void _startSyncTimer() {
    _syncTimer?.cancel();
    if (!_appResumed || _startedForToken == null) return;
    _syncTimer = Timer.periodic(AppTokens.realtimeSyncInterval, (_) {
      _syncNow();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    if (_appResumed && _startedForToken != null) {
      _syncNow();
      _startSyncTimer();
    } else {
      _syncTimer?.cancel();
      _syncTimer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _syncTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokenState = ref.watch(authTokenProvider);
    final token = tokenState.asData?.value;
    if (token != null && token.isNotEmpty) {
      _startAuthenticatedWork(token);
      return const MainShell();
    }
    _syncTimer?.cancel();
    _syncTimer = null;
    _startedForToken = null;
    if (tokenState.isLoading) {
      return const Scaffold(backgroundColor: AppTokens.background);
    }
    if (tokenState.hasError || token == null || token.isEmpty) {
      return const LoginScreen();
    }
    return const Scaffold(backgroundColor: AppTokens.background);
  }
}
