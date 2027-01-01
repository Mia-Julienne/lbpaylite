import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app_shell.dart';
import 'core/tokens.dart';
import 'data/repositories/repository_providers.dart';
import 'features/auth/login_screen.dart';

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
