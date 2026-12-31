import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../app_navigation.dart';
import '../local/local_database.dart';
import 'balance_repository.dart';
import 'pay_link_repository.dart';
import 'sync_meta_repository.dart';
import 'transaction_repository.dart';
import 'money_repository.dart';
import 'savings_repository.dart';
import 'profile_repository.dart';
import '../remote/api_client.dart';
import '../sync/sync_engine.dart';

final secureStorageProvider = Provider<FlutterSecureStorage>(
  (ref) => const FlutterSecureStorage(),
);

final authTokenProvider = FutureProvider<String?>((ref) {
  return ref.watch(secureStorageProvider).read(key: 'auth_token');
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient(
    secureStorage: ref.watch(secureStorageProvider),
    onAuthExpired: () async {
      ref.invalidate(authTokenProvider);
      appNavigatorKey.currentState?.pushNamedAndRemoveUntil('/', (_) => false);
    },
  );
  ref.onDispose(client.close);
  return client;
});

final moneyRepositoryProvider = Provider<MoneyRepository>((ref) {
  final repository = MoneyRepository(
    ref.watch(localDatabaseProvider),
    ref.watch(apiClientProvider),
    onSuccessfulMoneyAction: () => ref.read(syncEngineProvider).sync(),
  );
  ref.onDispose(repository.cancelPendingPolling);
  return repository;
});

final syncEngineProvider = Provider<SyncEngine>((ref) {
  final engine = SyncEngine(
    localDatabase: ref.watch(localDatabaseProvider),
    apiClient: ref.watch(apiClientProvider),
    balanceRepository: ref.watch(balanceRepositoryProvider),
    transactionRepository: ref.watch(transactionRepositoryProvider),
    payLinkRepository: ref.watch(payLinkRepositoryProvider),
    savingsRepository: ref.watch(savingsRepositoryProvider),
    syncMetaRepository: ref.watch(syncMetaRepositoryProvider),
    profileRepository: ref.watch(profileRepositoryProvider),
  );
  ref.onDispose(engine.cancel);
  return engine;
});

final savingsRepositoryProvider = Provider<SavingsRepository>(
  (ref) => SavingsRepository(
    ref.watch(localDatabaseProvider),
    ref.watch(apiClientProvider),
  ),
);

final savingsPotsProvider = StreamProvider<List<SavingsPot>>((ref) {
  return ref.watch(savingsRepositoryProvider).watchPots();
});

final savingsSavedThisMonthProvider = FutureProvider<int>(
  (ref) => ref.watch(savingsRepositoryProvider).savedThisMonth(),
);

final savingsPotProvider =
    StreamProvider.family<({SavingsPot? pot, List<PotEvent> events}), String>((
      ref,
      id,
    ) {
      return ref.watch(savingsRepositoryProvider).watchPot(id);
    });

final localDatabaseProvider = Provider<LocalDatabase>((ref) {
  final database = LocalDatabase();
  ref.onDispose(database.close);
  return database;
});

final balanceRepositoryProvider = Provider<BalanceRepository>(
  (ref) => BalanceRepository(ref.watch(localDatabaseProvider)),
);

final transactionRepositoryProvider = Provider<TransactionRepository>(
  (ref) => TransactionRepository(ref.watch(localDatabaseProvider)),
);

final payLinkRepositoryProvider = Provider<PayLinkRepository>(
  (ref) => PayLinkRepository(ref.watch(localDatabaseProvider)),
);

final syncMetaRepositoryProvider = Provider<SyncMetaRepository>(
  (ref) => SyncMetaRepository(ref.watch(localDatabaseProvider)),
);

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(
    ref.watch(localDatabaseProvider),
    ref.watch(apiClientProvider),
  ),
);

final localProfileProvider = StreamProvider<LocalProfile?>((ref) {
  return ref.watch(profileRepositoryProvider).watchProfile();
});

final balanceSnapshotProvider = StreamProvider((ref) {
  return ref.watch(balanceRepositoryProvider).watchSnapshot();
});

final latestTransactionsProvider = StreamProvider.family((ref, int limit) {
  return ref.watch(transactionRepositoryProvider).watchLatest(limit);
});

final filteredTransactionsProvider = StreamProvider.family((
  ref,
  TransactionFilter filter,
) {
  return ref.watch(transactionRepositoryProvider).watchFiltered(filter);
});

typedef TransactionPage = ({TransactionFilter filter, int limit});

final historyTransactionsProvider =
    StreamProvider.family<List<TransactionRecord>, TransactionPage>((
      ref,
      page,
    ) {
      return ref
          .watch(transactionRepositoryProvider)
          .watchFiltered(page.filter, limit: page.limit);
    });

final connectivityProvider = StreamProvider<bool>((ref) async* {
  final connectivity = Connectivity();
  bool isOnline(List<ConnectivityResult> results) =>
      results.any((result) => result != ConnectivityResult.none);

  try {
    yield isOnline(await connectivity.checkConnectivity());
  } catch (_) {
    // Connectivity is only a presentation hint; cached data remains usable.
    yield true;
  }
  yield* connectivity.onConnectivityChanged.map(isOnline);
});

final currentPayLinkProvider = StreamProvider((ref) {
  return ref.watch(payLinkRepositoryProvider).watchCurrent();
});

final syncMetaProvider = StreamProvider((ref) {
  return ref.watch(syncMetaRepositoryProvider).watch();
});
