import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/tokens.dart';
import '../../data/repositories/repository_providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_button.dart';
import '../../startup/startup_state.dart';
import 'app_lock_controller.dart';
import 'lock_screen.dart';

class AppLockOverlay extends ConsumerStatefulWidget {
  const AppLockOverlay({required this.child, this.onUnlocked, super.key});

  final Widget child;
  final VoidCallback? onUnlocked;

  @override
  ConsumerState<AppLockOverlay> createState() => _AppLockOverlayState();
}

class _AppLockOverlayState extends ConsumerState<AppLockOverlay>
    with WidgetsBindingObserver {
  String? _initializingToken;
  bool _offerShowing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      ref.read(appLockProvider.notifier).lockForBackground();
    }
  }

  void _refreshAfterUnlock() {
    final onUnlocked = widget.onUnlocked;
    if (onUnlocked != null) {
      onUnlocked();
      return;
    }
    unawaited(ref.read(syncEngineProvider).sync().catchError((_) {}));
    unawaited(
      ref.read(moneyRepositoryProvider).resumePending().catchError((_) {}),
    );
  }

  void _initialize(String token) {
    if (_initializingToken == token) return;
    _initializingToken = token;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await ref.read(appLockProvider.notifier).initializeSession(token);
      if (mounted) setState(() {});
    });
  }

  void _scheduleBiometricOffer() {
    if (_offerShowing) return;
    _offerShowing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_showBiometricOffer());
    });
  }

  Future<void> _showBiometricOffer() async {
    final controller = ref.read(appLockProvider.notifier);
    final navigator = Navigator.of(context);
    try {
      await AppBottomSheet.show<void>(
        context,
        children: [
          Text(
            'Unlock faster?',
            textAlign: TextAlign.center,
            style: AppTokens.t20bold.copyWith(color: AppTokens.text),
          ),
          Text(
            'Use your fingerprint or face to open LB Pay Lite. Your PIN still works anytime.',
            textAlign: TextAlign.center,
            style: AppTokens.body.copyWith(color: AppTokens.text),
          ),
          AppButton(
            label: 'Turn on',
            onPressed: () async {
              final enabled = await controller.enableBiometrics();
              if (enabled && mounted && navigator.mounted) navigator.pop();
            },
          ),
          AppButton(
            label: 'Not now',
            variant: AppButtonVariant.text,
            onPressed: () async {
              await controller.dismissBiometricOffer();
              if (mounted && navigator.mounted) navigator.pop();
            },
          ),
        ],
      );
    } finally {
      _offerShowing = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final token = ref.watch(authTokenProvider).asData?.value;
    final lock = ref.watch(appLockProvider);
    final startupComplete = ref.watch(startupRoutingProvider);
    ref.listen<AppLockState>(appLockProvider, (previous, next) {
      if (previous?.locked == true && !next.locked) _refreshAfterUnlock();
      if (next.shouldOfferBiometrics) _scheduleBiometricOffer();
    });

    final authenticated = token != null && token.isNotEmpty;
    if (!authenticated) {
      _initializingToken = null;
      return widget.child;
    }
    if (!startupComplete) return widget.child;
    if (!lock.sessionReady || lock.sessionToken != token) _initialize(token);
    if (lock.shouldOfferBiometrics) _scheduleBiometricOffer();

    final showLock =
        !lock.sessionReady || lock.sessionToken != token || lock.locked;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (showLock) const Positioned.fill(child: LockScreen()),
      ],
    );
  }
}
