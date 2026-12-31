import 'dart:async';

import 'package:sqflite/sqflite.dart';

import '../local/local_database.dart';

enum TransactionFilter { all, incoming, outgoing }

class TransactionRecord {
  const TransactionRecord({
    required this.id,
    required this.counterparty,
    required this.amountXaf,
    required this.status,
    required this.createdAt,
    this.feeXaf = 0,
    this.step,
    this.reference,
    this.note,
    this.network,
    this.serverSeq,
  });

  final String id;
  final String counterparty;
  final int amountXaf;
  final String status;
  final int feeXaf;
  final String? step;
  final String? reference;
  final String? note;
  final String? network;
  final DateTime createdAt;
  final int? serverSeq;

  factory TransactionRecord.fromMap(Map<String, Object?> map) =>
      TransactionRecord(
        id: map['id']! as String,
        counterparty: map['counterparty']! as String,
        amountXaf: _int(map['amount_xaf']),
        status: map['status']! as String,
        note: map['note'] as String?,
        network: map['network'] as String?,
        feeXaf: _int(map['fee_xaf']),
        step: map['step'] as String?,
        reference: map['reference'] as String?,
        createdAt: DateTime.parse(map['created_at']! as String).toLocal(),
        serverSeq: map['server_seq'] == null ? null : _int(map['server_seq']),
      );

  static int _int(Object? value) =>
      value is int ? value : int.tryParse('$value') ?? 0;

  Map<String, Object?> toMap() => {
    'id': id,
    'counterparty': counterparty,
    'amount_xaf': amountXaf,
    'status': status,
    'fee_xaf': feeXaf,
    'step': step,
    'reference': reference,
    'note': note,
    'network': network,
    'created_at': createdAt.toUtc().toIso8601String(),
    'server_seq': serverSeq,
  };
}

class TransactionRepository {
  TransactionRepository(this.localDatabase);

  final LocalDatabase localDatabase;
  final _changes = StreamController<void>.broadcast();

  Stream<List<TransactionRecord>> watchLatest(int limit) =>
      _watch(() => _query(limit: limit), _changes.stream);

  Stream<List<TransactionRecord>> watchFiltered(
    TransactionFilter filter, {
    int? limit,
  }) => _watch(() => _query(filter: filter, limit: limit), _changes.stream);

  Future<void> upsertBatch(Iterable<TransactionRecord> records) async {
    final db = await localDatabase.database;
    final batch = db.batch();
    for (final record in records) {
      batch.insert(
        'transactions',
        record.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
    _changes.add(null);
  }

  void notifyChanged() => _changes.add(null);

  Future<List<TransactionRecord>> _query({
    TransactionFilter filter = TransactionFilter.all,
    int? limit,
  }) async {
    final db = await localDatabase.database;
    final where = switch (filter) {
      TransactionFilter.all => null,
      TransactionFilter.incoming => 'amount_xaf > 0',
      TransactionFilter.outgoing => 'amount_xaf < 0',
    };
    final rows = await db.query(
      'transactions',
      where: where,
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows.map(TransactionRecord.fromMap).toList(growable: false);
  }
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
