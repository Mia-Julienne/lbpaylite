import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app_auth_gate.dart';
import '../core/config.dart';
import '../data/repositories/repository_providers.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/register_screen.dart';
import '../features/pin/pin_setup_screen.dart';
import '../features/pin/secure_pin_store.dart';
import 'startup_state.dart';
import '../widgets/splash_screen.dart';

enum StartupDestination { register, login, verifyEmail, createPin, home }

class StartupDecision {
  const StartupDecision(
    this.destination, {
    this.email,
    this.signupToken,
    this.emailVerified = false,
  });

  final StartupDestination destination;
  final String? email;
  final String? signupToken;
  final bool emailVerified;
}

final startupDecisionProvider = FutureProvider<StartupDecision>((ref) async {
  final preferences = ref.read(securePreferencesProvider);
  final decision = resolveStartupDecision(
    preferences,
    ref.read(localPinStoreProvider),
  );
  return decision.timeout(
    const Duration(seconds: 3),
    onTimeout: () => const StartupDecision(StartupDestination.login),
  );
});

Future<StartupDecision> resolveStartupDecision(
  SecurePreferences preferences,
  LocalPinStore pinStore,
) async {
  final values = await Future.wait<String?>([
    preferences.read(accountSeenKey),
    preferences.read('auth_token'),
    preferences.read(signupTokenKey),
    preferences.read(signupEmailKey),
    preferences.read(signupEmailVerifiedKey),
  ]);
  final accountSeen = values[0] == 'true';
  final token = values[1];
  final signupToken = values[2];
  final signupEmail = values[3];
  final emailVerified = values[4] == 'true';
  final hasPendingSignup =
      signupToken != null &&
      signupToken.isNotEmpty &&
      signupEmail != null &&
      signupEmail.isNotEmpty;

  if (hasPendingSignup && (token == null || token.isEmpty)) {
    return StartupDecision(
      emailVerified
          ? StartupDestination.createPin
          : StartupDestination.verifyEmail,
      email: signupEmail,
      signupToken: signupToken,
      emailVerified: emailVerified,
    );
  }
  if (token != null && token.isNotEmpty) {
    return StartupDecision(
      await pinStore.hasPin
          ? StartupDestination.home
          : StartupDestination.createPin,
    );
  }
  return StartupDecision(
    accountSeen ? StartupDestination.login : StartupDestination.register,
  );
}

final startupDatabaseWarmupProvider = Provider<Future<void>>((ref) async {
  await ref.read(localDatabaseProvider).database;
});

class StartupGate extends ConsumerStatefulWidget {
  const StartupGate({this.destinationBuilder, super.key});

  final Widget Function(StartupDecision decision)? destinationBuilder;

  @override
  ConsumerState<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends ConsumerState<StartupGate> {
  Timer? _minimumTimer;
  bool _minimumElapsed = false;
  bool _released = false;
  bool _releaseScheduled = false;
  StartupDecision? _releasedDecision;

  @override
  void initState() {
    super.initState();
    _minimumTimer = Timer(const Duration(milliseconds: kSplashMinMs), () {
      if (!mounted) return;
      setState(() => _minimumElapsed = true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(startupDatabaseWarmupProvider).catchError((_) {}));
    });
  }

  @override
  void dispose() {
    _minimumTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final decision = ref.watch(startupDecisionProvider);
    final resolved = decision.asData?.value;
    if (!_released && _minimumElapsed && resolved != null) {
      _scheduleRelease(resolved);
    }
    final finalDecision = _releasedDecision ?? resolved;
    if (_released && finalDecision != null) {
      return widget.destinationBuilder?.call(finalDecision) ??
          _destinationFor(finalDecision);
    }
    if (_minimumElapsed && decision.hasError) {
      const fallback = StartupDecision(StartupDestination.login);
      _scheduleRelease(fallback);
    }
    return const SplashScreen();
  }

  void _scheduleRelease(StartupDecision decision) {
    if (_releaseScheduled || _released) return;
    _releaseScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(startupRoutingProvider.notifier).markComplete();
      setState(() {
        _released = true;
        _releasedDecision = decision;
        _releaseScheduled = false;
      });
    });
  }

  Widget _destinationFor(StartupDecision decision) =>
      switch (decision.destination) {
        StartupDestination.register => const RegisterScreen(),
        StartupDestination.login => const LoginScreen(),
        StartupDestination.verifyEmail || StartupDestination.createPin =>
          decision.signupToken == null
              ? const PinSetupScreen()
              : RegisterScreen(
                  resumeEmail: decision.email,
                  resumeSignupToken: decision.signupToken,
                  resumeEmailVerified: decision.emailVerified,
                ),
        StartupDestination.home => const AuthGate(),
      };
}
