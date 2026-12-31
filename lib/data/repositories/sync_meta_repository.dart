import 'dart:async';

import 'package:sqflite/sqflite.dart';

import '../local/local_database.dart';

class SyncMeta {
  const SyncMeta({this.cursor, this.lastSyncedAt});

  final String? cursor;
  final DateTime? lastSyncedAt;
}

class SyncMetaRepository {
  SyncMetaRepository(this.localDatabase);

  final LocalDatabase localDatabase;
  final _changes = StreamController<void>.broadcast();

  Stream<SyncMeta> watch() => _watch(() async {
    final db = await localDatabase.database;
    final rows = await db.query('sync_meta');
    final values = {
      for (final row in rows) row['key']! as String: row['value'] as String?,
    };
    final synced = values['last_synced_at'];
    return SyncMeta(
      cursor: values['cursor'],
      lastSyncedAt: synced == null ? null : DateTime.parse(synced).toLocal(),
    );
  }, _changes.stream);

  Future<void> save({String? cursor, DateTime? lastSyncedAt}) async {
    final db = await localDatabase.database;
    final batch = db.batch();
    if (cursor != null) {
      batch.insert('sync_meta', {
        'key': 'cursor',
        'value': cursor,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    if (lastSyncedAt != null) {
      batch.insert('sync_meta', {
        'key': 'last_synced_at',
        'value': lastSyncedAt.toUtc().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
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
