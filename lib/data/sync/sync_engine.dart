import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../local/local_database.dart';
import '../remote/api_client.dart';
import '../repositories/balance_repository.dart';
import '../repositories/pay_link_repository.dart';
import '../repositories/profile_repository.dart';
import '../repositories/savings_repository.dart';
import '../repositories/sync_meta_repository.dart';
import '../repositories/transaction_repository.dart';

class SyncEngine {
  SyncEngine({
    required this.localDatabase,
    required this.apiClient,
    required this.balanceRepository,
    required this.transactionRepository,
    required this.payLinkRepository,
    required this.savingsRepository,
    required this.syncMetaRepository,
    required this.profileRepository,
  });

  final LocalDatabase localDatabase;
  final ApiClient apiClient;
  final BalanceRepository balanceRepository;
  final TransactionRepository transactionRepository;
  final PayLinkRepository payLinkRepository;
  final SavingsRepository savingsRepository;
  final SyncMetaRepository syncMetaRepository;
  final ProfileRepository profileRepository;
  Future<void>? _inFlight;
  var _requestedGeneration = 0;
  var _cancelled = false;

  void cancel() {
    _cancelled = true;
  }

  Future<void> sync() {
    if (_cancelled) return Future<void>.value();
    final current = _inFlight;
    _requestedGeneration += 1;
    if (current != null) return current;
    final task = _drainSyncRequests();
    _inFlight = task;
    return task.whenComplete(() {
      if (identical(_inFlight, task)) _inFlight = null;
    });
  }

  Future<void> _drainSyncRequests() async {
    var completedGeneration = 0;
    while (completedGeneration != _requestedGeneration) {
      if (_cancelled) return;
      completedGeneration = _requestedGeneration;
      await _performSync();
    }
  }

  Future<void> _performSync() async {
    if (_cancelled) return;
    final db = await localDatabase.database;
    final cursorRows = await db.query(
      'sync_meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['cursor'],
      limit: 1,
    );
    var cursor = cursorRows.isEmpty
        ? '0'
        : cursorRows.single['value'] as String? ?? '0';
    final outboxRows = await db.query(
      'outbox',
      where: 'type = ?',
      whereArgs: ['create_pay_link'],
      orderBy: 'created_at',
      limit: 200,
    );
    final ops = outboxRows.map(_payLinkOp).toList(growable: false);
    var firstPage = true;
    var hasMore = true;
    while (hasMore) {
      final response = await apiClient.post('/v1/sync', {
        'cursor': cursor,
        'ops': firstPage ? ops : const <Map<String, Object?>>[],
      });
      if (_cancelled) return;
      await _applyPage(response, outboxRows: firstPage ? outboxRows : const []);
      final nextCursor = response['cursor'];
      if (nextCursor is! String && nextCursor is! num) {
        throw const ApiException(
          0,
          'RESPONSE_INVALID',
          'The sync response did not contain a valid cursor.',
          retryable: true,
        );
      }
      cursor = '$nextCursor';
      hasMore = response['has_more'] == true;
      firstPage = false;
    }
    if (_cancelled) return;
    await profileRepository.refreshFromServer();
    if (_cancelled) return;
    await syncMetaRepository.save(lastSyncedAt: DateTime.now());
  }

  Map<String, Object?> _payLinkOp(Map<String, Object?> row) {
    final payload = Map<String, dynamic>.from(
      jsonDecode(row['payload']! as String) as Map,
    );
    return {
      'client_op_id': row['client_op_id'],
      'kind': 'create_pay_link',
      'payload': {
        if (payload['title'] != null) 'title': payload['title'],
        if (payload['amount_xaf'] != null) 'amount_xaf': payload['amount_xaf'],
      },
    };
  }

  Future<void> _applyPage(
    Map<String, dynamic> response, {
    required List<Map<String, Object?>> outboxRows,
  }) async {
    final changes = response['changes'];
    if (changes is! Map<String, dynamic>) {
      throw const ApiException(
        0,
        'RESPONSE_INVALID',
        'The sync response did not contain change data.',
        retryable: true,
      );
    }
    final notifyPotIds = <String>{};
    var balanceChanged = false;
    var transactionsChanged = false;
    var payLinksChanged = false;

    final db = await localDatabase.database;
    await db.transaction((txn) async {
      for (final result in _records(response['op_results'])) {
        final opId = result['client_op_id'] as String?;
        final payLink = result['pay_link'];
        if (opId == null || payLink is! Map) continue;
        final localOp = outboxRows.where((row) => row['client_op_id'] == opId);
        if (localOp.isEmpty) continue;
        final localPayload = Map<String, dynamic>.from(
          jsonDecode(localOp.first['payload']! as String) as Map,
        );
        final localId = localPayload['id'] as String?;
        final serverMap = Map<String, Object?>.from(payLink);
        if (localId != null && localId != serverMap['id']) {
          await txn.delete('pay_links', where: 'id = ?', whereArgs: [localId]);
        }
        await txn.insert(
          'pay_links',
          _payLinkRow(serverMap),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        await txn.delete(
          'outbox',
          where: 'client_op_id = ?',
          whereArgs: [opId],
        );
        payLinksChanged = true;
      }

      for (final row in _records(changes['balance'])) {
        await txn.insert('balance_snapshot', {
          'id': 1,
          'amount_xaf': _int(row['balance_xaf']),
          'as_of': _dateString(row['as_of']),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        balanceChanged = true;
      }

      for (final row in _records(changes['transactions'])) {
        final kind = row['kind'] as String? ?? 'transaction';
        final amount = _int(row['amount_xaf']);
        final fee = _int(row['fee_xaf']);
        await txn.insert('transactions', {
          'id': row['id'],
          'counterparty':
              row['counterparty'] ?? row['counterparty_phone'] ?? kind,
          'amount_xaf': _signedTransactionAmount(kind, amount, fee),
          'fee_xaf': fee,
          'status': row['status'] ?? 'success',
          'step': row['step'],
          'reference': row['reference'],
          'network': row['network'],
          'note': kind,
          'created_at': _dateString(row['created_at']),
          'server_seq': _int(row['server_seq']),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        transactionsChanged = true;
      }

      for (final row in _records(changes['pay_links'])) {
        await txn.insert(
          'pay_links',
          _payLinkRow(row),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        payLinksChanged = true;
      }

      for (final row in _records(changes['savings_pots'])) {
        await txn.insert('savings_pots', {
          'id': row['id'],
          'name': row['name'],
          'goal_xaf': _int(row['goal_xaf']),
          'rhythm': row['rhythm'],
          'amount_xaf': _int(row['amount_xaf']),
          'penalty_pct': _int(row['penalty_pct']),
          'auto_save': row['auto_save'] == true ? 1 : 0,
          'next_due_at': _dateString(row['next_due_at']),
          'streak': _int(row['streak']),
          'best_streak': _int(row['best_streak']),
          'status': row['status'],
          'balance_xaf': _int(row['balance_xaf']),
          'created_at': _dateString(row['created_at']),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        notifyPotIds.add(row['id']! as String);
      }

      for (final row in _records(changes['pot_events'])) {
        await txn.insert('pot_events', {
          'id': row['id'],
          'pot_id': row['pot_id'],
          'type': row['type'],
          'amount_xaf': _int(row['amount_xaf']),
          'transaction_id': row['transaction_id'],
          'reference': row['reference'],
          'created_at': _dateString(row['created_at']),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        notifyPotIds.add(row['pot_id']! as String);
      }

      final cursor = response['cursor'];
      if (cursor != null) {
        await txn.insert('sync_meta', {
          'key': 'cursor',
          'value': '$cursor',
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });

    if (balanceChanged) balanceRepository.notifyChanged();
    if (transactionsChanged) transactionRepository.notifyChanged();
    if (payLinksChanged) payLinkRepository.notifyChanged();
    if (notifyPotIds.isNotEmpty) {
      savingsRepository.notifySyncedChanges(notifyPotIds);
    }
    syncMetaRepository.notifyChanged();
  }

  static List<Map<String, Object?>> _records(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((row) => Map<String, Object?>.from(row))
        .toList(growable: false);
  }

  static Map<String, Object?> _payLinkRow(Map<String, Object?> row) => {
    'id': row['id'],
    'url': row['url'],
    'title': row['title'],
    'amount_xaf': row['amount_xaf'] == null ? null : _int(row['amount_xaf']),
    'sync_state': row['sync_state'] ?? 'synced',
    'created_at': _dateString(row['created_at']),
  };

  static String _dateString(Object? value) {
    if (value is DateTime) return value.toUtc().toIso8601String();
    if (value is String) return DateTime.parse(value).toUtc().toIso8601String();
    return DateTime.now().toUtc().toIso8601String();
  }

  static int _int(Object? value) =>
      value is int ? value : int.tryParse('$value') ?? 0;

  static int _signedTransactionAmount(String kind, int amount, int fee) =>
      switch (kind) {
        'deposit' => amount - fee,
        'pot_collect' || 'refund' => amount,
        'pot_quit' => amount - fee,
        _ => -(amount + fee),
      };
}
