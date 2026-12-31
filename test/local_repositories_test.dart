@TestOn('browser')
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lbpay_lite/dev/dev_seeder.dart';
import 'package:lbpay_lite/data/local/local_database.dart';
import 'package:lbpay_lite/data/repositories/balance_repository.dart';
import 'package:lbpay_lite/data/repositories/transaction_repository.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

void main() {
  late LocalDatabase database;

  setUp(() {
    database = LocalDatabase.inMemory(
      factory: databaseFactoryFfiWebNoWebWorker,
    );
  });

  tearDown(() => database.close());

  test('balance insert is emitted by a watcher', () async {
    final repository = BalanceRepository(database);
    final snapshots = StreamIterator(repository.watchSnapshot());

    expect(await snapshots.moveNext(), isTrue);
    expect(snapshots.current, isNull);

    final asOf = DateTime.utc(2026, 12, 29, 10, 15);
    await repository.upsert(BalanceSnapshot(amountXaf: 44000, asOf: asOf));

    expect(await snapshots.moveNext(), isTrue);
    expect(snapshots.current?.amountXaf, 44000);
    expect(snapshots.current?.asOf.toUtc(), asOf);
    await snapshots.cancel();
  });

  test('transaction watch emits upserts and filters by direction', () async {
    final repository = TransactionRepository(database);
    final all = StreamIterator(repository.watchFiltered(TransactionFilter.all));
    final incoming = StreamIterator(
      repository.watchFiltered(TransactionFilter.incoming),
    );
    final outgoing = StreamIterator(
      repository.watchFiltered(TransactionFilter.outgoing),
    );

    expect(await all.moveNext(), isTrue);
    expect(all.current, isEmpty);
    expect(await incoming.moveNext(), isTrue);
    expect(incoming.current, isEmpty);
    expect(await outgoing.moveNext(), isTrue);
    expect(outgoing.current, isEmpty);

    final now = DateTime.utc(2026, 12, 29, 10, 15);
    await repository.upsertBatch([
      TransactionRecord(
        id: 'incoming-1',
        counterparty: 'Amina Njoya',
        amountXaf: 5000,
        status: 'success',
        createdAt: now,
      ),
      TransactionRecord(
        id: 'outgoing-1',
        counterparty: 'Marché Central',
        amountXaf: -2500,
        status: 'success',
        createdAt: now.subtract(const Duration(minutes: 33)),
      ),
    ]);

    expect(await all.moveNext(), isTrue);
    expect(all.current.map((tx) => tx.id), ['incoming-1', 'outgoing-1']);
    expect(await incoming.moveNext(), isTrue);
    expect(incoming.current.map((tx) => tx.amountXaf), [5000]);
    expect(await outgoing.moveNext(), isTrue);
    expect(outgoing.current.map((tx) => tx.amountXaf), [-2500]);

    await all.cancel();
    await incoming.cancel();
    await outgoing.cancel();
  });

  test('debug cleanup removes only local demo fixtures', () async {
    final db = await database.database;
    await db.insert('transactions', {
      'id': 'seed-amina',
      'counterparty': 'Amina Njoya',
      'amount_xaf': 5000,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    await db.insert('transactions', {
      'id': 'server-transaction',
      'counterparty': 'Live user payment',
      'amount_xaf': 7000,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    await db.insert('pay_links', {
      'id': 'seed-pay-link',
      'url': 'https://lbpay.cm/@username',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });

    await DevSeeder(database).removeSeedFixtures();

    expect(
      await db.query(
        'transactions',
        where: 'id = ?',
        whereArgs: ['seed-amina'],
      ),
      isEmpty,
    );
    expect(
      await db.query(
        'transactions',
        where: 'id = ?',
        whereArgs: ['server-transaction'],
      ),
      hasLength(1),
    );
    expect(
      await db.query(
        'pay_links',
        where: 'id = ?',
        whereArgs: ['seed-pay-link'],
      ),
      isEmpty,
    );
  });
}
