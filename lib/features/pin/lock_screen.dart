import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/pin_pad.dart';
import 'app_lock_controller.dart';

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  final _pinPadController = PinPadController();
  Timer? _countdownTimer;
  bool _autoPromptStarted = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _countdownTimer = Timer.periodic(AppTokens.pinLockoutTick, (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _pinPadController.dispose();
    super.dispose();
  }

  Future<void> _submitPin(String pin) async {
    final result = await ref.read(appLockProvider.notifier).verifyPin(pin);
    if (!mounted) return;
    setState(() => _message = result.message);
  }

  Future<void> _tryBiometric() async {
    await ref.read(appLockProvider.notifier).tryBiometric();
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(appLockProvider);
    if (lock.sessionReady && lock.biometricEnabled && !_autoPromptStarted) {
      _autoPromptStarted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());
    }
    if (!lock.biometricPromptShowing && !lock.locked) {
      // The root overlay removes this screen as soon as local auth succeeds.
    }
    final remaining = lock.remainingSeconds();
    final biometricButtonVisible =
        lock.biometricEnabled &&
        lock.biometricAvailable &&
        lock.biometricAttempts < AppTokens.pinBiometricFailuresBeforeFallback;

    return Scaffold(
      backgroundColor: AppTokens.background,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(
                  AppTokens.screenHorizontalPadding,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'LB Pay Lite',
                      style: AppTokens.t22bold.copyWith(color: AppTokens.text),
                    ),
                    const SizedBox(height: AppTokens.gap32),
                    Text(
                      'Enter your PIN',
                      textAlign: TextAlign.center,
                      style: AppTokens.pinTitle.copyWith(color: AppTokens.text),
                    ),
                    const SizedBox(height: AppTokens.gap8),
                    Text(
                      'Unlock to continue',
                      textAlign: TextAlign.center,
                      style: AppTokens.t12.copyWith(
                        color: AppTokens.charcoal700,
                      ),
                    ),
                    const SizedBox(height: AppTokens.gap32),
                    PinPad(
                      controller: _pinPadController,
                      enabled: lock.sessionReady && remaining == 0,
                      onSubmit: _submitPin,
                    ),
                    if (remaining > 0) ...[
                      const SizedBox(height: AppTokens.gap12),
                      Text(
                        'Try again in $remaining seconds.',
                        textAlign: TextAlign.center,
                        style: AppTokens.t14medium.copyWith(
                          color: AppTokens.formError,
                        ),
                      ),
                    ] else if (_message != null) ...[
                      const SizedBox(height: AppTokens.gap12),
                      Text(
                        _message!,
                        textAlign: TextAlign.center,
                        style: AppTokens.t14.copyWith(
                          color: AppTokens.formError,
                        ),
                      ),
                    ],
                    if (biometricButtonVisible) ...[
                      const SizedBox(height: AppTokens.gap8),
                      AppButton(
                        label: 'Use fingerprint / face',
                        variant: AppButtonVariant.text,
                        leadingIcon: LucideIcons.fingerprint,
                        semanticLabel: 'Unlock with fingerprint or face',
                        onPressed: _tryBiometric,
                      ),
                    ],
                    const SizedBox(height: AppTokens.gap16),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.screenHorizontalPadding,
              ),
              child: Center(
                child: AppButton(
                  label: 'Forgot PIN? Log out',
                  variant: AppButtonVariant.text,
                  semanticLabel: 'Forgot PIN? Log out',
                  onPressed: () => ref.read(appLockProvider.notifier).logout(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
