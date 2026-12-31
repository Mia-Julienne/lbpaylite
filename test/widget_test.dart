import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lbpay_lite/core/format.dart';
import 'package:lbpay_lite/core/tokens.dart';
import 'package:lbpay_lite/data/repositories/balance_repository.dart';
import 'package:lbpay_lite/data/repositories/profile_repository.dart';
import 'package:lbpay_lite/data/repositories/repository_providers.dart';
import 'package:lbpay_lite/data/repositories/sync_meta_repository.dart';
import 'package:lbpay_lite/data/repositories/transaction_repository.dart';
import 'package:lbpay_lite/features/balance/balance_screen.dart';
import 'package:lbpay_lite/features/account/account_screen.dart';
import 'package:lbpay_lite/features/auth/login_screen.dart';
import 'package:lbpay_lite/features/auth/register_screen.dart';
import 'package:lbpay_lite/features/history/history_screen.dart';
import 'package:lbpay_lite/app_shell.dart';
import 'package:lbpay_lite/app_navigation.dart';
import 'package:lbpay_lite/features/placeholder/placeholder_screen.dart';
import 'package:lbpay_lite/widgets/transaction_row.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  testWidgets('login and registration screens link to each other', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          initialRoute: '/login',
          routes: {
            '/login': (_) => const LoginScreen(),
            '/register': (_) => const RegisterScreen(),
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text("Don't have an account?"), findsOneWidget);

    await tester.tap(find.text('Register'));
    await tester.pumpAndSettle();
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Have an account?'), findsOneWidget);

    await tester.ensureVisible(find.text('Sign in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text("Don't have an account?"), findsOneWidget);
  });

  testWidgets('formats balances and local timestamps', (tester) async {
    final now = DateTime(2026, 10, 14, 8);

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            Text(formatBalance(44000)),
            Text(formatSigned(5000)),
            Text(formatSigned(-2500)),
            Text(formatWhen(DateTime(2026, 10, 14, 10, 15), now: now)),
            Text(formatWhen(DateTime(2026, 10, 13, 16, 20), now: now)),
            Text(formatWhen(DateTime(2026, 10, 12, 15, 5), now: now)),
            Text(formatSavedAt(DateTime(2026, 10, 14, 10, 15))),
          ],
        ),
      ),
    );

    expect(find.text('44.000 XAF'), findsOneWidget);
    expect(find.text('+5,000 XAF'), findsOneWidget);
    expect(find.text('-2,500 XAF'), findsOneWidget);
    expect(find.text('Today, 10:15 AM'), findsOneWidget);
    expect(find.text('Yesterday, 4:20 PM'), findsOneWidget);
    expect(find.text('Mon 12 Oct, 3:05 PM'), findsOneWidget);
    expect(find.text('10:15 AM'), findsOneWidget);
  });

  testWidgets('outgoing transaction amounts use the error red token', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TransactionRow(
            tx: TransactionRowData(
              counterparty: 'Marché Central',
              occurredAt: DateTime(2026, 10, 14, 9, 42),
              amountXaf: 2500,
              direction: TransactionDirection.outgoing,
            ),
          ),
        ),
      ),
    );

    final amount = tester.widget<Text>(find.text('-2,500 XAF'));
    expect(amount.style?.color, AppTokens.formError);
  });

  testWidgets(
    'balance uses cached data, masks the amount, and leaves room for recent payments',
    (tester) async {
      await tester.pumpWidget(
        _balanceApp(
          snapshot: BalanceSnapshot(
            amountXaf: 44000,
            asOf: DateTime(2026, 12, 30, 10, 15),
          ),
          transactions: [_incoming, _outgoing],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('LBPay Lite'), findsOneWidget);
      expect(find.text('44.000 XAF'), findsOneWidget);
      expect(find.text('Recent payments'), findsOneWidget);
      expect(find.text('Amina Njoya'), findsOneWidget);
      expect(find.text('Marché Central'), findsOneWidget);
      expect(find.text('Add money'), findsNothing);
      expect(find.text('Withdraw'), findsNothing);
      expect(find.text('Savings'), findsNothing);

      await tester.tap(find.bySemanticsLabel('Hide balance'));
      await tester.pump();
      expect(find.text('•••••• XAF'), findsOneWidget);
    },
  );

  const bottomTabLabels = [
    'Send',
    'Receive',
    'Save',
    'Home',
    'Add',
    'History',
    'Account',
  ];
  for (final width in [320.0, 360.0, 412.0]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets(
        'bottom navigation labels fit at $width dp and ${scale * 100}% font scale',
        (tester) async {
          tester.view.physicalSize = Size(width, 760);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const Scaffold(
                body: SizedBox.expand(),
                bottomNavigationBar: BottomTabBar(
                  selected: MainTab.home,
                  onSelected: _ignoreTab,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final barRect = tester.getRect(find.byType(BottomTabBar));
          for (var index = 0; index < bottomTabLabels.length; index++) {
            final label = bottomTabLabels[index];
            final labelFinder = find.text(label);
            expect(labelFinder, findsOneWidget);
            final labelRect = tester.getRect(labelFinder);
            expect(
              labelRect.width,
              greaterThan(0),
              reason: '$label has no width',
            );
            expect(
              labelRect.height,
              greaterThan(0),
              reason: '$label has no height',
            );
            expect(labelRect.top, greaterThanOrEqualTo(barRect.top));
            expect(labelRect.bottom, lessThanOrEqualTo(barRect.bottom));
            final semanticName = index == 4 ? 'Add to wallet' : label;
            expect(
              find.bySemanticsLabel('$semanticName, Tab ${index + 1} of 7'),
              findsOneWidget,
            );
            final tabTarget = tester.getSize(
              find.bySemanticsLabel('$semanticName, Tab ${index + 1} of 7'),
            );
            expect(tabTarget.width, greaterThanOrEqualTo(48));
            expect(tabTarget.height, greaterThanOrEqualTo(48));
          }
        },
      );
    }
  }

  testWidgets('account shows the profile details cached by sync', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localProfileProvider.overrideWith(
            (ref) => Stream.value(
              LocalProfile(
                id: 'user-one',
                handle: 'emma',
                displayName: 'Emma Julienne',
                email: 'emma@example.test',
                phone: '237681234567',
                createdAt: DateTime(2026, 10, 14),
                kycLevel: 2,
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: AccountScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('EJ'), findsOneWidget);
    expect(find.text('Emma Julienne'), findsNWidgets(2));
    expect(find.text('emma@example.test'), findsOneWidget);
    expect(find.text('+237 681 234 567'), findsOneWidget);
    expect(find.text('@emma'), findsNWidgets(2));
    expect(find.text('14 Oct 2026'), findsOneWidget);
    expect(find.text('Level 2'), findsOneWidget);
    expect(find.bySemanticsLabel('Log out of LBPay Lite'), findsOneWidget);
  });

  testWidgets('balance shows the offline panel when no balance is cached', (
    tester,
  ) async {
    await tester.pumpWidget(_balanceApp(snapshot: null, offline: true));
    await tester.pumpAndSettle();
    expect(find.text('You’re offline'), findsOneWidget);
    expect(find.text('Reconnect to check for updates.'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Offline • Saved'), findsNothing);
  });

  testWidgets(
    'balance shows empty and error panels from local repository states',
    (tester) async {
      await tester.pumpWidget(_balanceApp(snapshot: null));
      await tester.pumpAndSettle();
      expect(find.text('No balance yet'), findsOneWidget);
      expect(find.text('Open pay link'), findsOneWidget);

      await tester.pumpWidget(
        _balanceApp(snapshot: null, error: StateError('database error')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Can’t load balance'), findsOneWidget);
    },
  );

  testWidgets(
    'history filters local transactions and shows offline pill with saved rows',
    (tester) async {
      final allPage = (filter: TransactionFilter.all, limit: 30);
      final incomingPage = (filter: TransactionFilter.incoming, limit: 30);
      final outgoingPage = (filter: TransactionFilter.outgoing, limit: 30);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            connectivityProvider.overrideWith((ref) => Stream.value(false)),
            syncMetaProvider.overrideWith(
              (ref) => Stream.value(
                SyncMeta(lastSyncedAt: DateTime(2026, 12, 30, 10, 15)),
              ),
            ),
            historyTransactionsProvider(allPage)
                .overrideWith((ref) => Stream.value([_incoming, _outgoing])),
            historyTransactionsProvider(incomingPage)
                .overrideWith((ref) => Stream.value([_incoming])),
            historyTransactionsProvider(outgoingPage)
                .overrideWith((ref) => Stream.value([_outgoing])),
          ],
          child: const MaterialApp(home: HistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('History'), findsOneWidget);
      expect(find.text('Offline • Saved 10:15 AM'), findsOneWidget);
      expect(find.text('Amina Njoya'), findsOneWidget);
      expect(find.text('Marché Central'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Money In'));
      await tester.pumpAndSettle();
      expect(find.text('Amina Njoya'), findsOneWidget);
      expect(find.text('Marché Central'), findsNothing);
    },
  );

  testWidgets('history renders offline, empty, and error panels', (
    tester,
  ) async {
    final allPage = (filter: TransactionFilter.all, limit: 30);
    final incomingPage = (filter: TransactionFilter.incoming, limit: 30);
    final outgoingPage = (filter: TransactionFilter.outgoing, limit: 30);

    Future<void> pumpHistory({
      required bool offline,
      List<TransactionRecord> transactions = const [],
      bool error = false,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            connectivityProvider.overrideWith((ref) => Stream.value(!offline)),
            syncMetaProvider.overrideWith(
              (ref) => Stream.value(const SyncMeta()),
            ),
            historyTransactionsProvider(allPage).overrideWith(
              (ref) => error
                  ? Stream.error(StateError('database error'))
                  : Stream.value(transactions),
            ),
            historyTransactionsProvider(incomingPage).overrideWith(
              (ref) => error
                  ? Stream.error(StateError('database error'))
                  : Stream.value(transactions),
            ),
            historyTransactionsProvider(outgoingPage).overrideWith(
              (ref) => error
                  ? Stream.error(StateError('database error'))
                  : Stream.value(transactions),
            ),
          ],
          child: const MaterialApp(home: HistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpHistory(offline: true);
    expect(find.text('You’re offline'), findsOneWidget);
    await pumpHistory(offline: false);
    expect(find.text('No transactions yet'), findsOneWidget);
    await pumpHistory(offline: false, error: true);
    expect(find.text('Can’t load history'), findsOneWidget);
  });
}

void _ignoreTab(MainTab _) {}

final _incoming = TransactionRecord(
  id: 'incoming',
  counterparty: 'Amina Njoya',
  amountXaf: 5000,
  status: 'success',
  createdAt: DateTime(2026, 12, 30, 10, 15),
);

final _outgoing = TransactionRecord(
  id: 'outgoing',
  counterparty: 'Marché Central',
  amountXaf: -2500,
  status: 'success',
  createdAt: DateTime(2026, 12, 30, 9, 42),
);

Widget _balanceApp({
  required BalanceSnapshot? snapshot,
  List<TransactionRecord> transactions = const [],
  bool offline = false,
  Object? error,
}) => ProviderScope(
  key: UniqueKey(),
  overrides: [
    balanceSnapshotProvider.overrideWith(
      (ref) => error == null ? Stream.value(snapshot) : Stream.error(error),
    ),
    latestTransactionsProvider(3)
        .overrideWith((ref) => Stream.value(transactions)),
    syncMetaProvider.overrideWith((ref) => Stream.value(const SyncMeta())),
    connectivityProvider.overrideWith((ref) => Stream.value(!offline)),
  ],
  child: MaterialApp(
    home: const BalanceScreen(),
    routes: {'/add-money': (_) => const PlaceholderScreen(title: 'Add money')},
  ),
);
