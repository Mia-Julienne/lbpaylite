import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:lbpay_lite/data/repositories/repository_providers.dart';
import 'package:lbpay_lite/data/remote/api_client.dart';
import 'package:lbpay_lite/features/pin/app_lock_controller.dart';
import 'package:lbpay_lite/features/pin/app_lock_overlay.dart';
import 'package:lbpay_lite/features/pin/secure_pin_store.dart';
import 'package:lbpay_lite/startup/startup_state.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('paused locks the app and resumed keeps the lock until PIN', (
    tester,
  ) async {
    await _pumpLockApp(tester, store: _PinStore(initiallyHasPin: true));
    await tester.pumpAndSettle();
    expect(find.text('Enter your PIN'), findsOneWidget);

    for (final digit in ['1', '2', '3', '4']) {
      await tester.tap(find.byKey(ValueKey<String>('pin-key-$digit')));
    }
    await tester.tap(find.byKey(const ValueKey<String>('pin-key-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Protected screen'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('Enter your PIN'), findsOneWidget);
  });

  testWidgets('inactive alone does not lock the app', (tester) async {
    await _pumpLockApp(tester, store: _PinStore(initiallyHasPin: false));
    await tester.pumpAndSettle();
    expect(find.text('Protected screen'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('Protected screen'), findsOneWidget);
    expect(find.text('Enter your PIN'), findsNothing);
  });

  testWidgets('biometric success unlocks the app', (tester) async {
    final biometric = _Biometric(success: true);
    await _pumpLockApp(
      tester,
      store: _PinStore(initiallyHasPin: true),
      biometric: biometric,
      savedBiometric: true,
    );
    await tester.pumpAndSettle();
    expect(biometric.calls, 1);
    expect(find.text('Protected screen'), findsOneWidget);
    expect(find.text('Enter your PIN'), findsNothing);
  });

  testWidgets('biometric failure leaves the PIN keypad available', (
    tester,
  ) async {
    final biometric = _Biometric(success: false);
    await _pumpLockApp(
      tester,
      store: _PinStore(initiallyHasPin: true),
      biometric: biometric,
      savedBiometric: true,
    );
    await tester.pumpAndSettle();
    expect(biometric.calls, 1);
    expect(find.text('Enter your PIN'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('pin-key-submit')),
      findsOneWidget,
    );
  });
}

Future<void> _pumpLockApp(
  WidgetTester tester, {
  required _PinStore store,
  _Biometric? biometric,
  bool savedBiometric = false,
}) async {
  final preferences = _Preferences(
    values: {
      if (savedBiometric) 'app_biometric_enabled': 'true',
      if (savedBiometric) 'app_biometric_offer_resolved': 'true',
    },
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authTokenProvider.overrideWith((ref) async => 'test-token'),
        startupRoutingProvider.overrideWith(_StartupComplete.new),
        apiClientProvider.overrideWithValue(_TestApiClient()),
        securePreferencesProvider.overrideWithValue(preferences),
        localPinStoreProvider.overrideWithValue(store),
        biometricAuthenticatorProvider.overrideWithValue(
          biometric ?? _Biometric(success: false),
        ),
      ],
      child: MaterialApp(
        builder: (context, child) => AppLockOverlay(
          onUnlocked: () {},
          child: child ?? const SizedBox.shrink(),
        ),
        home: const Scaffold(body: Center(child: Text('Protected screen'))),
      ),
    ),
  );
}

class _TestApiClient extends ApiClient {
  _TestApiClient() : super(secureStorage: const FlutterSecureStorage());

  @override
  Future<Map<String, dynamic>> get(String path) async => {'pin_set': false};

  @override
  Future<Map<String, dynamic>> post(
    String path,
    Map<String, Object?> body, {
    String? idempotencyKey,
  }) async => {};
}

class _StartupComplete extends StartupRoutingController {
  @override
  bool build() => true;
}

class _Preferences implements SecurePreferences {
  _Preferences({Map<String, String>? values})
    : values = values ?? <String, String>{};

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _PinStore extends LocalPinStore {
  _PinStore({required bool initiallyHasPin})
    : _hasPin = initiallyHasPin,
      super(_Preferences());

  bool _hasPin;

  @override
  Future<bool> get hasPin async => _hasPin;

  @override
  Future<bool> verify(String pin) async => pin == '1234';

  @override
  Future<void> savePin(String pin) async {
    _hasPin = true;
  }

  @override
  Future<void> clear() async {
    _hasPin = false;
  }
}

class _Biometric implements BiometricAuthenticator {
  _Biometric({required this.success});

  final bool success;
  int calls = 0;

  @override
  Future<bool> get hasStrongBiometric async => true;

  @override
  Future<bool> authenticate() async {
    calls++;
    return success;
  }
}
