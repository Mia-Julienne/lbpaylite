import 'package:flutter/foundation.dart' show kDebugMode;

import '../data/local/local_database.dart';

class DevSeeder {
  const DevSeeder(this.localDatabase);

  final LocalDatabase localDatabase;

  Future<void> removeSeedFixtures() async {
    if (!kDebugMode) return;
    final db = await localDatabase.database;
    await db.transaction((txn) async {
      await txn.delete(
        'transactions',
        where: 'id IN (?, ?, ?)',
        whereArgs: ['seed-amina', 'seed-marche', 'seed-mireille'],
      );
      await txn.delete(
        'pay_links',
        where: 'id = ?',
        whereArgs: ['seed-pay-link'],
      );
    });
  }

  Future<bool> seedIfEmpty() async {
    if (!kDebugMode || !const bool.fromEnvironment('SEED')) return false;

    final db = await localDatabase.database;
    return db.transaction((txn) async {
      for (final table in [
        'profile',
        'balance_snapshot',
        'transactions',
        'pay_links',
        'outbox',
        'sync_meta',
      ]) {
        final rows = await txn.rawQuery('SELECT 1 FROM $table LIMIT 1');
        if (rows.isNotEmpty) return false;
      }

      final now = DateTime.now();
      DateTime localTime(int daysAgo, int hour, int minute) =>
          DateTime(now.year, now.month, now.day - daysAgo, hour, minute);
      final timestamp = now.toUtc().toIso8601String();
      await txn.insert('balance_snapshot', {
        'id': 1,
        'amount_xaf': 44000,
        'as_of': timestamp,
      });
      final seededTransactions = [
        ('seed-amina', 'Amina Njoya', 5000, localTime(0, 10, 15)),
        ('seed-marche', 'Marché Central', -2500, localTime(0, 9, 42)),
        ('seed-mireille', 'Mireille Talla', 10000, localTime(1, 16, 20)),
      ];
      for (final (id, counterparty, amount, createdAt) in seededTransactions) {
        await txn.insert('transactions', {
          'id': id,
          'counterparty': counterparty,
          'amount_xaf': amount,
          'status': 'success',
          'created_at': createdAt.toUtc().toIso8601String(),
        });
      }
      await txn.insert('pay_links', {
        'id': 'seed-pay-link',
        'url': 'https://lbpay.cm/@username',
        'sync_state': 'synced',
        'created_at': timestamp,
      });
      return true;
    });
  }
}
