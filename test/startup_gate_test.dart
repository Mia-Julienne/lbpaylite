import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lbpay_lite/core/config.dart';
import 'package:lbpay_lite/features/pin/app_lock_controller.dart';
import 'package:lbpay_lite/features/pin/secure_pin_store.dart';
import 'package:lbpay_lite/startup/startup_gate.dart';
import 'package:lbpay_lite/startup/startup_state.dart';
import 'package:lbpay_lite/widgets/splash_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('first launch routing uses only saved secure values', () async {
    final preferences = _Preferences();
    final pinStore = LocalPinStore(preferences);

    expect(
      (await resolveStartupDecision(preferences, pinStore)).destination,
      StartupDestination.register,
    );

    preferences.values[accountSeenKey] = 'true';
    expect(
      (await resolveStartupDecision(preferences, pinStore)).destination,
      StartupDestination.login,
    );

    preferences.values['auth_token'] = 'access-token';
    expect(
      (await resolveStartupDecision(preferences, pinStore)).destination,
      StartupDestination.createPin,
    );

    await pinStore.savePin('1234');
    expect(
      (await resolveStartupDecision(preferences, pinStore)).destination,
      StartupDestination.home,
    );
  });

  test('pending email verification resumes before PIN setup', () async {
    final preferences = _Preferences({
      accountSeenKey: 'true',
      signupTokenKey: 'signup-token',
      signupEmailKey: 'emma@example.test',
      signupEmailVerifiedKey: 'false',
    });
    final decision = await resolveStartupDecision(
      preferences,
      LocalPinStore(preferences),
    );

    expect(decision.destination, StartupDestination.verifyEmail);
    expect(decision.email, 'emma@example.test');
    expect(decision.signupToken, 'signup-token');
  });

  test('logout cleanup preserves the local account-seen marker', () async {
    final preferences = _Preferences({
      accountSeenKey: 'true',
      'auth_token': 'access-token',
      signupTokenKey: 'pending-token',
    });

    await clearSessionPreferences(preferences);

    expect(preferences.values, {accountSeenKey: 'true'});
  });

  testWidgets(
    'splash is the first asset-only frame and lasts at least 1500ms',
    (tester) async {
      const decision = StartupDecision(StartupDestination.register);
      await _pumpStartup(tester, decision);

      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.text('LB Pay Lite'), findsOneWidget);
      final logo = tester.widget<Image>(find.byType(Image));
      expect(logo.image, isA<AssetImage>());
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Image && widget.image is NetworkImage,
        ),
        findsNothing,
      );

      await tester.pump(const Duration(milliseconds: kSplashMinMs - 1));
      expect(find.byType(SplashScreen), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(find.text('Register destination'), findsOneWidget);
    },
  );

  testWidgets('startup routes to login, PIN setup, verification, or home', (
    tester,
  ) async {
    const cases = <(StartupDecision, String)>[
      (StartupDecision(StartupDestination.login), 'Login destination'),
      (StartupDecision(StartupDestination.createPin), 'PIN setup destination'),
      (
        StartupDecision(
          StartupDestination.verifyEmail,
          email: 'emma@example.test',
          signupToken: 'signup-token',
        ),
        'Email verification destination',
      ),
      (StartupDecision(StartupDestination.home), 'Home destination'),
    ];

    for (final (decision, label) in cases) {
      await _pumpStartup(tester, decision);
      await tester.pump(const Duration(milliseconds: kSplashMinMs));
      await tester.pump();
      expect(find.text(label), findsOneWidget);
    }
  });
}

Future<void> _pumpStartup(WidgetTester tester, StartupDecision decision) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        startupDecisionProvider.overrideWith((ref) async => decision),
        startupDatabaseWarmupProvider.overrideWithValue(Future<void>.value()),
      ],
      child: MaterialApp(
        home: StartupGate(
          destinationBuilder: (resolved) => Scaffold(
            body: Center(
              child: Text(switch (resolved.destination) {
                StartupDestination.register => 'Register destination',
                StartupDestination.login => 'Login destination',
                StartupDestination.verifyEmail =>
                  'Email verification destination',
                StartupDestination.createPin => 'PIN setup destination',
                StartupDestination.home => 'Home destination',
              }),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

class _Preferences implements SecurePreferences {
  _Preferences([Map<String, String>? values]) : values = values ?? {};

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}
