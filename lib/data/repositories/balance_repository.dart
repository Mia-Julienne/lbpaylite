import 'dart:async';

import 'package:sqflite/sqflite.dart';

import '../local/local_database.dart';

class BalanceSnapshot {
  const BalanceSnapshot({required this.amountXaf, required this.asOf});

  final int amountXaf;
  final DateTime asOf;

  factory BalanceSnapshot.fromMap(Map<String, Object?> map) => BalanceSnapshot(
    amountXaf: map['amount_xaf']! as int,
    asOf: DateTime.parse(map['as_of']! as String).toLocal(),
  );
}

class BalanceRepository {
  BalanceRepository(this.localDatabase);

  final LocalDatabase localDatabase;
  final _changes = StreamController<void>.broadcast();

  Stream<BalanceSnapshot?> watchSnapshot() => _watch(() async {
    final db = await localDatabase.database;
    final rows = await db.query('balance_snapshot', where: 'id = 1', limit: 1);
    return rows.isEmpty ? null : BalanceSnapshot.fromMap(rows.single);
  }, _changes.stream);

  Future<void> upsert(BalanceSnapshot snapshot) async {
    final db = await localDatabase.database;
    await db.insert('balance_snapshot', {
      'id': 1,
      'amount_xaf': snapshot.amountXaf,
      'as_of': snapshot.asOf.toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _changes.add(null);
  }

  void notifyChanged() => _changes.add(null);
}

Stream<T> _watch<T>(Future<T> Function() query, Stream<void> changes) {
  late final StreamController<T> controller;
  StreamSubscription<void>? subscription;
  var generation = 0;

  Future<void> refresh() async {
    final current = ++generation;
    try {
      final result = await query();
      if (current == generation && !controller.isClosed) controller.add(result);
    } catch (error, stackTrace) {
      if (!controller.isClosed) controller.addError(error, stackTrace);
    }
  }

  controller = StreamController<T>(
    onListen: () {
      subscription = changes.listen((_) => refresh());
      refresh();
    },
    onCancel: () => subscription?.cancel(),
  );
  return controller.stream;
}
