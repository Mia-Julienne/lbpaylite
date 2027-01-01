@TestOn('browser')
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lbpay_lite/data/local/local_database.dart';
import 'package:lbpay_lite/data/remote/api_client.dart';
import 'package:lbpay_lite/data/repositories/profile_repository.dart';
import 'package:lbpay_lite/data/repositories/repository_providers.dart';
import 'package:lbpay_lite/data/repositories/transaction_repository.dart';
import 'package:lbpay_lite/features/pin/app_lock_controller.dart';
import 'package:lbpay_lite/features/pin/secure_pin_store.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

void main() {
  test(
    'logout clears local data and a second user sees only their records',
    () async {
      final database = LocalDatabase.inMemory(
        factory: databaseFactoryFfiWebNoWebWorker,
      );
      final preferences = _Preferences({
        'auth_token': 'first-token',
        'account_seen': 'true',
        'app_biometric_enabled': 'true',
        'app_biometric_offer_resolved': 'true',
        'local_pin_verifier': 'old-pin-verifier',
      });
      final container = ProviderContainer(
        overrides: [
          authTokenProvider.overrideWith(
            (ref) async => preferences.values['auth_token'],
          ),
          securePreferencesProvider.overrideWithValue(preferences),
          localDatabaseProvider.overrideWithValue(database),
          apiClientProvider.overrideWithValue(_TestApiClient()),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await database.close();
      });

      final profiles = container.read(profileRepositoryProvider);
      final transactions = container.read(transactionRepositoryProvider);
      await profiles.upsert(_profile('first-user', 'first'));
      await transactions.upsertBatch([_transaction('old-transaction', 1000)]);
      await database.database.then((db) async {
        await db.insert('outbox', {
          'client_op_id': 'queued-link',
          'type': 'create_pay_link',
          'payload': '{}',
          'created_at': '2026-12-31T10:00:00.000Z',
        });
      });

      await container.read(appLockProvider.notifier).logout();

      expect(preferences.values, {'account_seen': 'true'});
      expect(await profiles.readProfile(), isNull);
      expect(await transactions.watchLatest(30).first, isEmpty);
      final tables = await (await database.database).rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
      );
      for (final row in tables) {
        final name = row['name'] as String;
        expect(
          await (await database.database).rawQuery(
            'SELECT COUNT(*) AS count FROM "$name"',
          ),
          everyElement(containsPair('count', 0)),
          reason: '$name should be cleared on logout',
        );
      }

      preferences.values['auth_token'] = 'second-token';
      expect(await container.read(authTokenProvider.future), 'second-token');
      final secondProfiles = ProfileRepository(database, _TestApiClient());
      final secondTransactions = TransactionRepository(database);
      await secondProfiles.upsert(_profile('second-user', 'second'));
      await secondTransactions.upsertBatch([
        _transaction('new-transaction', 2500),
      ]);
      expect((await secondProfiles.readProfile())?.id, 'second-user');
      expect(
        (await secondTransactions.watchLatest(30).first).map((row) => row.id),
        ['new-transaction'],
      );
    },
  );
}

LocalProfile _profile(String id, String name) => LocalProfile(
  id: id,
  handle: name,
  displayName: name,
  email: '$name@example.test',
  phone: '237681234567',
  createdAt: DateTime.utc(2026, 12, 31),
  kycLevel: 0,
);

TransactionRecord _transaction(String id, int amount) => TransactionRecord(
  id: id,
  counterparty: id,
  amountXaf: amount,
  status: 'success',
  createdAt: DateTime.utc(2026, 12, 31),
);

class _Preferences implements SecurePreferences {
  _Preferences(this.values);

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _TestApiClient extends ApiClient {
  _TestApiClient() : super(secureStorage: const FlutterSecureStorage());
}
