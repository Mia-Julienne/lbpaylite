import 'dart:async';
import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../local/local_database.dart';
import '../remote/api_client.dart';

class SavingsPot {
  const SavingsPot({
    required this.id,
    required this.name,
    required this.goalXaf,
    required this.rhythm,
    required this.amountXaf,
    required this.penaltyPct,
    required this.autoSave,
    required this.nextDueAt,
    required this.streak,
    required this.bestStreak,
    required this.status,
    required this.balanceXaf,
    required this.createdAt,
  });

  final String id;
  final String name;
  final int goalXaf;
  final String rhythm;
  final int amountXaf;
  final int penaltyPct;
  final bool autoSave;
  final DateTime nextDueAt;
  final int streak;
  final int bestStreak;
  final String status;
  final int balanceXaf;
  final DateTime createdAt;

  int get progressPercent =>
      goalXaf <= 0 ? 0 : ((balanceXaf * 100) ~/ goalXaf).clamp(0, 100);
  bool get atGoal => balanceXaf >= goalXaf;

  factory SavingsPot.fromMap(Map<String, Object?> row) => SavingsPot(
    id: row['id']! as String,
    name: row['name']! as String,
    goalXaf: _int(row['goal_xaf']),
    rhythm: row['rhythm']! as String,
    amountXaf: _int(row['amount_xaf']),
    penaltyPct: _int(row['penalty_pct']),
    autoSave: row['auto_save'] == true || _int(row['auto_save']) == 1,
    nextDueAt: DateTime.parse(row['next_due_at']! as String).toLocal(),
    streak: _int(row['streak']),
    bestStreak: _int(row['best_streak']),
    status: row['status']! as String,
    balanceXaf: _int(row['balance_xaf']),
    createdAt: DateTime.parse(row['created_at']! as String).toLocal(),
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'goal_xaf': goalXaf,
    'rhythm': rhythm,
    'amount_xaf': amountXaf,
    'penalty_pct': penaltyPct,
    'auto_save': autoSave ? 1 : 0,
    'next_due_at': nextDueAt.toUtc().toIso8601String(),
    'streak': streak,
    'best_streak': bestStreak,
    'status': status,
    'balance_xaf': balanceXaf,
    'created_at': createdAt.toUtc().toIso8601String(),
  };
}

class PotEvent {
  const PotEvent({
    required this.id,
    required this.potId,
    required this.type,
    required this.amountXaf,
    required this.createdAt,
    this.transactionId,
    this.reference,
  });

  final String id;
  final String potId;
  final String type;
  final int amountXaf;
  final DateTime createdAt;
  final String? transactionId;
  final String? reference;

  factory PotEvent.fromMap(Map<String, Object?> row) => PotEvent(
    id: row['id']! as String,
    potId: row['pot_id']! as String,
    type: row['type']! as String,
    amountXaf: _int(row['amount_xaf']),
    createdAt: DateTime.parse(row['created_at']! as String).toLocal(),
    transactionId: row['transaction_id'] as String?,
    reference: row['reference'] as String?,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'pot_id': potId,
    'type': type,
    'amount_xaf': amountXaf,
    'created_at': createdAt.toUtc().toIso8601String(),
    'transaction_id': transactionId,
    'reference': reference,
  };
}

class QuitPreview {
  const QuitPreview({
    required this.balanceXaf,
    required this.costXaf,
    required this.payoutXaf,
  });

  final int balanceXaf;
  final int costXaf;
  final int payoutXaf;

  factory QuitPreview.fromMap(Map<String, dynamic> row) => QuitPreview(
    balanceXaf: _int(row['balanceXaf']),
    costXaf: _int(row['costXaf']),
    payoutXaf: _int(row['payoutXaf']),
  );
}

int _int(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

class SavingsRepository {
  SavingsRepository(this.localDatabase, this.apiClient);

  final LocalDatabase localDatabase;
  final ApiClient apiClient;
  final _potsChanged = StreamController<void>.broadcast();
  final _potChanged = <String, StreamController<void>>{};
  static const _uuid = Uuid();

  Stream<List<SavingsPot>> watchPots() => _watch(() async {
    final db = await localDatabase.database;
    final rows = await db.query('savings_pots', orderBy: 'created_at DESC');
    return rows.map(SavingsPot.fromMap).toList(growable: false);
  }, _potsChanged.stream);

  Future<int> savedThisMonth() async {
    final db = await localDatabase.database;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month).toUtc().toIso8601String();
    final rows = await db.rawQuery(
      "SELECT COALESCE(SUM(amount_xaf), 0) AS total FROM pot_events WHERE created_at >= ? AND type IN ('deposit', 'auto_save')",
      [start],
    );
    final value = rows.single['total'];
    return value is int ? value : int.tryParse('$value') ?? 0;
  }

  Stream<({SavingsPot? pot, List<PotEvent> events})> watchPot(String id) =>
      _watch(() async {
        final db = await localDatabase.database;
        final potRows = await db.query(
          'savings_pots',
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        final eventRows = await db.query(
          'pot_events',
          where: 'pot_id = ?',
          whereArgs: [id],
          orderBy: 'created_at DESC',
        );
        return (
          pot: potRows.isEmpty ? null : SavingsPot.fromMap(potRows.single),
          events: eventRows.map(PotEvent.fromMap).toList(growable: false),
        );
      }, _changesFor(id).stream);

  StreamController<void> _changesFor(String id) =>
      _potChanged.putIfAbsent(id, StreamController<void>.broadcast);

  Future<List<SavingsPot>> refreshPots() async {
    final response = await apiClient.get('/v1/pots');
    final pots = (response['pots'] as List<dynamic>? ?? const [])
        .map(
          (item) => SavingsPot.fromMap(Map<String, Object?>.from(item as Map)),
        )
        .toList(growable: false);
    await _cachePots(pots);
    return pots;
  }

  Future<({SavingsPot pot, List<PotEvent> events})?> refreshPot(
    String id,
  ) async {
    final response = await apiClient.get('/v1/pots/$id');
    final pot = SavingsPot.fromMap(Map<String, Object?>.from(response));
    final events = (response['events'] as List<dynamic>? ?? const [])
        .map((item) => PotEvent.fromMap(Map<String, Object?>.from(item as Map)))
        .toList(growable: false);
    await _cachePot(pot, events);
    return (pot: pot, events: events);
  }

  Future<SavingsPot> createPot({
    required String name,
    required int goalXaf,
    required String rhythm,
    required int amountXaf,
    required int penaltyPct,
    required bool autoSave,
  }) async {
    final response = await apiClient.post('/v1/pots', {
      'name': name,
      'goal_xaf': goalXaf,
      'rhythm': rhythm,
      'amount_xaf': amountXaf,
      'penalty_pct': penaltyPct,
      'auto_save': autoSave,
    });
    final pot = SavingsPot.fromMap(Map<String, Object?>.from(response));
    await _cachePot(pot, const []);
    return pot;
  }

  Future<SavingsPot> setAutoSave(SavingsPot pot, bool enabled) async {
    final response = await apiClient.patch('/v1/pots/${pot.id}', {
      'auto_save': enabled,
    });
    final updated = SavingsPot.fromMap(Map<String, Object?>.from(response));
    await _cachePot(updated, null);
    return updated;
  }

  Future<QuitPreview> quitPreview(String potId) async =>
      QuitPreview.fromMap(await apiClient.get('/v1/pots/$potId/quit-preview'));

  Future<String> prepareAction({
    required String potId,
    required String action,
    required Map<String, Object?> payload,
  }) async {
    final db = await localDatabase.database;
    final encoded = jsonEncode(payload);
    final existing = await db.query(
      'savings_attempts',
      where: 'pot_id = ? AND action = ? AND payload = ? AND status = ?',
      whereArgs: [potId, action, encoded, 'submitting'],
      orderBy: 'created_at DESC',
      limit: 1,
    );
    if (existing.isNotEmpty) {
      return existing.single['idempotency_key']! as String;
    }
    final key = _uuid.v4();
    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('savings_attempts', {
      'idempotency_key': key,
      'pot_id': potId,
      'action': action,
      'payload': encoded,
      'status': 'submitting',
      'created_at': now,
      'updated_at': now,
    });
    return key;
  }

  Future<SavingsPot> runMoneyAction({
    required String potId,
    required String action,
    required String idempotencyKey,
    required Map<String, Object?> payload,
    required String pin,
  }) async {
    final db = await localDatabase.database;
    final path = switch (action) {
      'deposit' => '/v1/pots/$potId/deposit',
      'collect' => '/v1/pots/$potId/collect',
      'quit' => '/v1/pots/$potId/quit',
      _ => throw ArgumentError.value(action, 'action'),
    };
    try {
      final result = await apiClient.post(path, {
        ...payload,
        'pin': pin,
      }, idempotencyKey: idempotencyKey);
      final pot = SavingsPot.fromMap(
        Map<String, Object?>.from(result['pot'] as Map),
      );
      await _cachePot(pot, null);
      await db.delete(
        'savings_attempts',
        where: 'idempotency_key = ?',
        whereArgs: [idempotencyKey],
      );
      return pot;
    } on ApiException catch (error) {
      if (!error.retryable && error.code != 'PIN_VERIFICATION_FAILED') {
        await db.delete(
          'savings_attempts',
          where: 'idempotency_key = ?',
          whereArgs: [idempotencyKey],
        );
      }
      rethrow;
    }
  }

  Future<void> _cachePots(List<SavingsPot> pots) async {
    final db = await localDatabase.database;
    await db.transaction((txn) async {
      for (final pot in pots) {
        await txn.insert(
          'savings_pots',
          pot.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
    _potsChanged.add(null);
    for (final pot in pots) {
      _changesFor(pot.id).add(null);
    }
  }

  Future<void> _cachePot(SavingsPot pot, List<PotEvent>? events) async {
    final db = await localDatabase.database;
    await db.transaction((txn) async {
      await txn.insert(
        'savings_pots',
        pot.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      if (events != null) {
        await txn.delete(
          'pot_events',
          where: 'pot_id = ?',
          whereArgs: [pot.id],
        );
        for (final event in events) {
          await txn.insert(
            'pot_events',
            event.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });
    _potsChanged.add(null);
    _changesFor(pot.id).add(null);
  }

  void notifySyncedChanges(Iterable<String> potIds) {
    _potsChanged.add(null);
    for (final potId in potIds) {
      _changesFor(potId).add(null);
    }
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
