import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'app_auth_gate.dart';
import 'app_navigation.dart';
import 'app_shell.dart';
import 'core/theme.dart';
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
import 'features/pin/pin_setup_screen.dart';
import 'startup/startup_gate.dart';

void main() => runLbPayLite();

void runLbPayLite({void Function()? configureWebDatabase}) {
  LucideIcons.forceCompileTimeTreeShaking();
  WidgetsFlutterBinding.ensureInitialized();
  configureSecureScreen();
  configureWebDatabase?.call();
  final container = ProviderContainer();
  runApp(AppProviderRoot(container: container, child: const MyApp()));
  unawaited(initializeDateFormatting('en'));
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
      initialRoute: '/startup',
      routes: {
        '/startup': (_) => const StartupGate(),
        '/': (_) => const AuthGate(),
        '/app': (_) => const AuthGate(),
        '/login': (_) => const LoginScreen(),
        '/register': (_) => const RegisterScreen(),
        '/pin-setup': (_) => const PinSetupScreen(),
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
