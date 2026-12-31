@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:lbpay_lite/data/local/local_database.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

void main() {
  final factory = databaseFactoryFfiWebNoWebWorker;

  Future<Database> createVersionOne(String path) => factory.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, _) => LocalDatabase.migrations[0](db),
    ),
  );

  Future<Database> upgradeToVersionTwo(String path) => factory.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 2,
      onUpgrade: (db, oldVersion, newVersion) async {
        for (var version = oldVersion + 1; version <= newVersion; version++) {
          await LocalDatabase.migrations[version - 1](db);
        }
      },
    ),
  );

  Future<Database> createVersionFive(String path) => factory.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 5,
      onCreate: (db, _) async {
        for (var version = 1; version <= 5; version++) {
          await LocalDatabase.migrations[version - 1](db);
        }
      },
    ),
  );

  test(
    'v1 to v2 preserves transactions and adds money and savings schema',
    () async {
      final path = 'lbpay-v1-to-v2-${DateTime.now().microsecondsSinceEpoch}.db';
      final oldDatabase = await createVersionOne(path);
      await oldDatabase.insert('transactions', {
        'id': 'existing-tx',
        'counterparty': 'Amina Njoya',
        'amount_xaf': 5000,
        'status': 'success',
        'created_at': '2026-12-31T10:15:00.000Z',
      });
      await oldDatabase.close();

      final database = await upgradeToVersionTwo(path);
      addTearDown(database.close);

      final transactionColumns = await database.rawQuery(
        'PRAGMA table_info(transactions)',
      );
      final columnNames = transactionColumns.map((row) => row['name']).toSet();
      expect(
        columnNames,
        containsAll(['fee_xaf', 'status', 'step', 'reference', 'network']),
      );
      final transaction = (await database.query(
        'transactions',
        where: 'id = ?',
        whereArgs: ['existing-tx'],
      )).single;
      expect(transaction['counterparty'], 'Amina Njoya');
      expect(transaction['amount_xaf'], 5000);
      expect(transaction['fee_xaf'], 0);
      expect(transaction['status'], 'success');

      final tables = await database.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      expect(
        tables.map((row) => row['name']),
        containsAll(['savings_pots', 'pot_events', 'pending_money']),
      );
      final pendingColumns = await database.rawQuery(
        'PRAGMA table_info(pending_money)',
      );
      expect(
        pendingColumns.map((row) => row['name']),
        containsAll([
          'id',
          'kind',
          'idempotency_key',
          'request_json',
          'created_at',
        ]),
      );

      await database.insert('pending_money', {
        'id': 'attempt-1',
        'kind': 'deposit',
        'idempotency_key': 'key-1',
        'request_json': '{"amount":1000}',
        'created_at': '2026-12-31T10:15:00.000Z',
      });
      expect(await database.query('pending_money'), hasLength(1));
    },
  );

  test('v1 to v2 savings tables enforce server value constraints', () async {
    final path =
        'lbpay-v1-to-v2-checks-${DateTime.now().microsecondsSinceEpoch}.db';
    final oldDatabase = await createVersionOne(path);
    await oldDatabase.close();

    final database = await upgradeToVersionTwo(path);
    addTearDown(database.close);

    await expectLater(
      database.insert('savings_pots', {
        'id': 'bad-pot',
        'name': 'Goal',
        'goal_xaf': 10000,
        'rhythm': 'yearly',
        'amount_xaf': 1000,
        'penalty_pct': 5,
        'next_due_at': '2027-01-01T00:00:00.000Z',
        'status': 'active',
        'created_at': '2026-12-31T10:15:00.000Z',
      }),
      throwsA(isA<DatabaseException>()),
    );
  });

  test(
    'v5 to v6 adds account profile fields and preserves existing profile',
    () async {
      final path = 'lbpay-v5-to-v6-${DateTime.now().microsecondsSinceEpoch}.db';
      final oldDatabase = await createVersionFive(path);
      await oldDatabase.insert('profile', {
        'id': 'existing-user',
        'handle': 'emma',
        'display_name': 'Emma Julienne',
      });
      await oldDatabase.close();

      final database = await factory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 6,
          onUpgrade: (db, oldVersion, newVersion) async {
            for (
              var version = oldVersion + 1;
              version <= newVersion;
              version++
            ) {
              await LocalDatabase.migrations[version - 1](db);
            }
          },
        ),
      );
      addTearDown(database.close);

      final columns = await database.rawQuery('PRAGMA table_info(profile)');
      expect(
        columns.map((row) => row['name']),
        containsAll(['email', 'phone', 'created_at', 'kyc_level']),
      );
      final profile = (await database.query('profile')).single;
      expect(profile['id'], 'existing-user');
      expect(profile['display_name'], 'Emma Julienne');
      expect(profile['kyc_level'], 0);
    },
  );
}
