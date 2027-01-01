import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../../core/tokens.dart';
import '../../app_navigation.dart';
import '../../data/remote/api_client.dart';
import '../../data/repositories/repository_providers.dart';
import 'secure_pin_store.dart';

abstract interface class BiometricAuthenticator {
  Future<bool> get hasStrongBiometric;
  Future<bool> authenticate();
}

class LocalAuthBiometricAuthenticator implements BiometricAuthenticator {
  LocalAuthBiometricAuthenticator([LocalAuthentication? authentication])
    : _authentication = authentication ?? LocalAuthentication();

  final LocalAuthentication _authentication;

  @override
  Future<bool> get hasStrongBiometric async {
    if (kIsWeb) return false;
    try {
      return (await _authentication.getAvailableBiometrics()).contains(
        BiometricType.strong,
      );
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> authenticate() async {
    if (kIsWeb) return false;
    try {
      return await _authentication.authenticate(
        localizedReason: 'Unlock LBPay Lite',
        biometricOnly: true,
        sensitiveTransaction: true,
        persistAcrossBackgrounding: false,
      );
    } on LocalAuthException {
      return false;
    } catch (_) {
      return false;
    }
  }
}

final biometricAuthenticatorProvider = Provider<BiometricAuthenticator>(
  (ref) => LocalAuthBiometricAuthenticator(),
);

final appLockProvider = NotifierProvider<AppLockController, AppLockState>(
  AppLockController.new,
);

Future<void> clearSessionPreferences(SecurePreferences preferences) async {
  for (final key in [
    'app_biometric_enabled',
    'app_biometric_offer_resolved',
    'app_pin_failed_attempts',
    'app_pin_lockout_count',
    'app_pin_locked_until',
    'auth_token',
    'pending_signup_token',
    'pending_signup_email',
    'pending_signup_email_verified',
  ]) {
    await preferences.delete(key);
  }
}

class AppLockState {
  const AppLockState({
    this.sessionToken,
    this.sessionReady = false,
    this.locked = false,
    this.pinConfigured = false,
    this.biometricAvailable = false,
    this.biometricEnabled = false,
    this.biometricOfferResolved = false,
    this.biometricPromptShowing = false,
    this.biometricAttempts = 0,
    this.failedPinAttempts = 0,
    this.lockoutCount = 0,
    this.lockedUntil,
  });

  final String? sessionToken;
  final bool sessionReady;
  final bool locked;
  final bool pinConfigured;
  final bool biometricAvailable;
  final bool biometricEnabled;
  final bool biometricOfferResolved;
  final bool biometricPromptShowing;
  final int biometricAttempts;
  final int failedPinAttempts;
  final int lockoutCount;
  final DateTime? lockedUntil;

  bool get shouldOfferBiometrics =>
      sessionReady &&
      pinConfigured &&
      !locked &&
      biometricAvailable &&
      !biometricEnabled &&
      !biometricOfferResolved;

  int remainingSeconds([DateTime? now]) {
    final until = lockedUntil;
    if (until == null) return 0;
    final seconds = until.difference(now ?? DateTime.now()).inSeconds;
    return seconds > 0 ? seconds + 1 : 0;
  }

  AppLockState copyWith({
    String? sessionToken,
    bool? sessionReady,
    bool? locked,
    bool? pinConfigured,
    bool? biometricAvailable,
    bool? biometricEnabled,
    bool? biometricOfferResolved,
    bool? biometricPromptShowing,
    int? biometricAttempts,
    int? failedPinAttempts,
    int? lockoutCount,
    DateTime? lockedUntil,
    bool clearLockout = false,
    bool clearSessionToken = false,
  }) => AppLockState(
    sessionToken: clearSessionToken ? null : sessionToken ?? this.sessionToken,
    sessionReady: sessionReady ?? this.sessionReady,
    locked: locked ?? this.locked,
    pinConfigured: pinConfigured ?? this.pinConfigured,
    biometricAvailable: biometricAvailable ?? this.biometricAvailable,
    biometricEnabled: biometricEnabled ?? this.biometricEnabled,
    biometricOfferResolved:
        biometricOfferResolved ?? this.biometricOfferResolved,
    biometricPromptShowing:
        biometricPromptShowing ?? this.biometricPromptShowing,
    biometricAttempts: biometricAttempts ?? this.biometricAttempts,
    failedPinAttempts: failedPinAttempts ?? this.failedPinAttempts,
    lockoutCount: lockoutCount ?? this.lockoutCount,
    lockedUntil: clearLockout ? null : lockedUntil ?? this.lockedUntil,
  );
}

class PinAttemptResult {
  const PinAttemptResult({
    required this.accepted,
    this.remainingSeconds = 0,
    this.message,
  });

  final bool accepted;
  final int remainingSeconds;
  final String? message;
}

class AppLockController extends Notifier<AppLockState> {
  static const _biometricEnabledKey = 'app_biometric_enabled';
  static const _biometricOfferResolvedKey = 'app_biometric_offer_resolved';
  static const _pinFailedKey = 'app_pin_failed_attempts';
  static const _pinLockoutCountKey = 'app_pin_lockout_count';
  static const _pinLockedUntilKey = 'app_pin_locked_until';

  bool _leaveNextSessionUnlocked = false;

  @override
  AppLockState build() => const AppLockState();

  SecurePreferences get _preferences => ref.read(securePreferencesProvider);
  LocalPinStore get _pinStore => ref.read(localPinStoreProvider);

  Future<void> initializeSession(String token) async {
    if (state.sessionReady && state.sessionToken == token) return;

    final pinExistsLocally = await _pinStore.hasPin;
    var pinConfigured = pinExistsLocally;
    if (!pinExistsLocally) {
      try {
        final me = await ref.read(apiClientProvider).get('/v1/me');
        pinConfigured = me['pin_set'] == true;
      } catch (_) {
        // A previously signed-in user stays behind the lock if this check is offline.
        pinConfigured = true;
      }
    }

    final strongBiometric = await ref
        .read(biometricAuthenticatorProvider)
        .hasStrongBiometric;
    final savedBiometricChoice =
        await _preferences.read(_biometricEnabledKey) == 'true';
    final biometricEnabled = savedBiometricChoice && strongBiometric;
    final offerResolved =
        await _preferences.read(_biometricOfferResolvedKey) == 'true';
    if (savedBiometricChoice && !strongBiometric) {
      await _preferences.write(_biometricEnabledKey, 'false');
    }

    final failures =
        int.tryParse(await _preferences.read(_pinFailedKey) ?? '') ?? 0;
    final lockouts =
        int.tryParse(await _preferences.read(_pinLockoutCountKey) ?? '') ?? 0;
    final lockedUntilMs = int.tryParse(
      await _preferences.read(_pinLockedUntilKey) ?? '',
    );
    final lockedUntil = lockedUntilMs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(lockedUntilMs);
    final lockedByTimeout =
        lockedUntil != null && lockedUntil.isAfter(DateTime.now());
    final skipLock = _leaveNextSessionUnlocked;
    _leaveNextSessionUnlocked = false;
    state = AppLockState(
      sessionToken: token,
      sessionReady: true,
      locked: pinConfigured && !skipLock,
      pinConfigured: pinConfigured,
      biometricAvailable: strongBiometric,
      biometricEnabled: biometricEnabled,
      biometricOfferResolved: offerResolved,
      failedPinAttempts: failures,
      lockoutCount: lockouts,
      lockedUntil: lockedByTimeout ? lockedUntil : null,
    );
  }

  void lockForBackground() {
    if (!state.sessionReady ||
        !state.pinConfigured ||
        state.biometricPromptShowing) {
      return;
    }
    state = state.copyWith(
      locked: true,
      biometricAttempts: 0,
      biometricPromptShowing: false,
    );
  }

  Future<PinAttemptResult> verifyPin(String pin) async {
    final remaining = state.remainingSeconds();
    if (remaining > 0) {
      return PinAttemptResult(
        accepted: false,
        remainingSeconds: remaining,
        message: 'Too many attempts. Try again in $remaining seconds.',
      );
    }

    if (await _pinStore.verify(pin)) {
      // The local verifier is the fast unlock path after the first successful
      // server verification. Money endpoints still require their own PIN check.
    } else if (await _pinStore.hasPin) {
      return _recordWrongPin();
    } else {
      try {
        await ref.read(apiClientProvider).post('/v1/pin/verify', {'pin': pin});
        await _pinStore.savePin(pin);
      } on ApiException catch (error) {
        final remainingSeconds =
            int.tryParse('${error.details['remaining_seconds']}') ?? 0;
        if (remainingSeconds > 0) {
          final until = DateTime.now().add(Duration(seconds: remainingSeconds));
          state = state.copyWith(lockedUntil: until);
          await _preferences.write(
            _pinLockedUntilKey,
            '${until.millisecondsSinceEpoch}',
          );
          return PinAttemptResult(
            accepted: false,
            remainingSeconds: remainingSeconds,
            message:
                'Too many attempts. Try again in $remainingSeconds seconds.',
          );
        }
        return PinAttemptResult(
          accepted: false,
          message: error.code == 'PIN_VERIFICATION_FAILED'
              ? 'Incorrect PIN. Try again.'
              : error.message,
        );
      } catch (_) {
        return const PinAttemptResult(
          accepted: false,
          message:
              'Could not verify your PIN. Check your connection and try again.',
        );
      }
    }

    await _clearPinFailures();
    state = state.copyWith(
      locked: false,
      failedPinAttempts: 0,
      clearLockout: true,
    );
    return const PinAttemptResult(accepted: true);
  }

  Future<PinAttemptResult> _recordWrongPin() async {
    var failures = state.failedPinAttempts + 1;
    var lockouts = state.lockoutCount;
    DateTime? lockedUntil;
    if (failures >= AppTokens.pinFailuresBeforeLockout) {
      final initialSeconds = AppTokens.pinInitialLockout.inSeconds;
      final cappedSeconds = math.min(
        initialSeconds * (1 << math.min(lockouts, 20)),
        AppTokens.pinMaximumLockout.inSeconds,
      );
      lockedUntil = DateTime.now().add(Duration(seconds: cappedSeconds));
      failures = 0;
      lockouts += 1;
      await _preferences.write(
        _pinLockedUntilKey,
        '${lockedUntil.millisecondsSinceEpoch}',
      );
      await _preferences.write(_pinLockoutCountKey, '$lockouts');
      await _preferences.write(_pinFailedKey, '0');
      state = state.copyWith(
        failedPinAttempts: 0,
        lockoutCount: lockouts,
        lockedUntil: lockedUntil,
      );
      return PinAttemptResult(
        accepted: false,
        remainingSeconds: cappedSeconds,
        message: 'Too many attempts. Try again in $cappedSeconds seconds.',
      );
    }
    await _preferences.write(_pinFailedKey, '$failures');
    state = state.copyWith(failedPinAttempts: failures);
    return const PinAttemptResult(
      accepted: false,
      message: 'Incorrect PIN. Try again.',
    );
  }

  Future<bool> tryBiometric() async {
    // Biometrics only unlock the app; every money action still requires the
    // PIN to be verified by the server.
    if (!state.biometricEnabled ||
        !state.biometricAvailable ||
        state.biometricPromptShowing ||
        state.biometricAttempts >=
            AppTokens.pinBiometricFailuresBeforeFallback) {
      return false;
    }
    state = state.copyWith(biometricPromptShowing: true);
    var authenticated = false;
    try {
      authenticated = await ref
          .read(biometricAuthenticatorProvider)
          .authenticate();
    } catch (_) {
      authenticated = false;
    } finally {
      state = state.copyWith(biometricPromptShowing: false);
    }

    if (authenticated) {
      state = state.copyWith(locked: false, biometricAttempts: 0);
      return true;
    }

    final stillAvailable = await ref
        .read(biometricAuthenticatorProvider)
        .hasStrongBiometric;
    if (!stillAvailable) await disableBiometrics();
    state = state.copyWith(biometricAttempts: state.biometricAttempts + 1);
    return false;
  }

  Future<bool> enableBiometrics() async {
    if (!state.biometricAvailable || kIsWeb) return false;
    state = state.copyWith(biometricPromptShowing: true);
    var authenticated = false;
    try {
      authenticated = await ref
          .read(biometricAuthenticatorProvider)
          .authenticate();
    } catch (_) {
      authenticated = false;
    } finally {
      state = state.copyWith(biometricPromptShowing: false);
    }
    if (!authenticated) return false;
    await _preferences.write(_biometricEnabledKey, 'true');
    await _preferences.write(_biometricOfferResolvedKey, 'true');
    state = state.copyWith(
      biometricEnabled: true,
      biometricOfferResolved: true,
    );
    return true;
  }

  Future<void> dismissBiometricOffer() async {
    await _preferences.write(_biometricEnabledKey, 'false');
    await _preferences.write(_biometricOfferResolvedKey, 'true');
    state = state.copyWith(
      biometricEnabled: false,
      biometricOfferResolved: true,
    );
  }

  Future<void> disableBiometrics() async {
    await _preferences.write(_biometricEnabledKey, 'false');
    state = state.copyWith(biometricEnabled: false);
  }

  Future<void> localPinCreated(String pin) async {
    await _pinStore.savePin(pin);
    await _clearPinFailures();
    _leaveNextSessionUnlocked = true;
    state = state.copyWith(
      sessionReady: false,
      locked: false,
      pinConfigured: true,
      failedPinAttempts: 0,
      clearLockout: true,
    );
  }

  Future<void> logout() async {
    ref.read(syncEngineProvider).cancel();
    ref.read(moneyRepositoryProvider).cancelPendingPolling();
    ref.invalidate(syncEngineProvider);
    ref.invalidate(moneyRepositoryProvider);
    ref.invalidate(apiClientProvider);
    await ref.read(localDatabaseProvider).clearAllTables();
    await _pinStore.clear();
    await clearSessionPreferences(_preferences);
    _leaveNextSessionUnlocked = false;
    state = const AppLockState();
    final resetProviders = resetAppProviderContainer;
    if (resetProviders != null) {
      appNavigatorKey.currentState?.pushNamedAndRemoveUntil('/', (_) => false);
      resetProviders();
    } else {
      ref.invalidate(authTokenProvider);
      appNavigatorKey.currentState?.pushNamedAndRemoveUntil('/', (_) => false);
    }
  }

  Future<void> _clearPinFailures() async {
    await Future.wait([
      _preferences.write(_pinFailedKey, '0'),
      _preferences.write(_pinLockoutCountKey, '0'),
      _preferences.delete(_pinLockedUntilKey),
    ]);
  }
}
