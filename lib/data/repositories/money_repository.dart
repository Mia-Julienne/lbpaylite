import 'dart:async';
import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../local/local_database.dart';
import '../remote/api_client.dart';

enum MoneyKind { transfer, deposit, withdrawal }

class MoneyTransaction {
  const MoneyTransaction({
    required this.id,
    required this.reference,
    required this.kind,
    required this.status,
    required this.amountXaf,
    required this.feeXaf,
    this.step,
    this.creditedXaf,
    this.ussdHint,
    this.counterparty,
    this.errorCode,
    this.network,
  });

  final String id;
  final String reference;
  final MoneyKind kind;
  final String status;
  final String? step;
  final int amountXaf;
  final int feeXaf;
  final int? creditedXaf;
  final String? ussdHint;
  final String? counterparty;
  final String? errorCode;
  final String? network;

  bool get isPending => status == 'pending';
  bool get isSuccess => status == 'success';

  factory MoneyTransaction.fromMap(Map<String, Object?> row, MoneyKind kind) =>
      MoneyTransaction(
        id: row['id']! as String,
        reference: row['reference'] as String? ?? '',
        kind: kind,
        status: row['status'] as String? ?? 'pending',
        step: row['step'] as String?,
        amountXaf: _asInt(row['amount_xaf']),
        feeXaf: _asInt(row['fee_xaf']),
        creditedXaf: row['credited_xaf'] == null
            ? null
            : _asInt(row['credited_xaf']),
        ussdHint: row['ussdHint'] as String? ?? row['ussd_hint'] as String?,
        counterparty: row['counterparty'] as String?,
        errorCode: row['error_code'] as String?,
        network: row['network'] as String?,
      );

  static int _asInt(Object? value) =>
      value is int ? value : int.tryParse('$value') ?? 0;
}

class MoneyRepository {
  MoneyRepository(
    this.localDatabase,
    this.apiClient, {
    this.onSuccessfulMoneyAction,
  });

  final LocalDatabase localDatabase;
  final ApiClient apiClient;
  final Future<void> Function()? onSuccessfulMoneyAction;
  static const _uuid = Uuid();
  var _pollGeneration = 0;

  void cancelPendingPolling() {
    _pollGeneration++;
  }

  static int feeFor(int amountXaf, int basisPoints) =>
      (amountXaf * basisPoints + 9999) ~/ 10000;

  Future<String> createAttempt({
    required MoneyKind kind,
    required int amountXaf,
    required Map<String, Object?> payload,
    String? counterparty,
  }) async {
    final db = await localDatabase.database;
    final encodedPayload = jsonEncode(payload);
    final existing = await db.query(
      'money_attempts',
      where: 'kind = ? AND payload = ? AND status IN (?, ?)',
      whereArgs: [kind.name, encodedPayload, 'submitting', 'pending'],
      orderBy: 'created_at DESC',
      limit: 1,
    );
    if (existing.isNotEmpty) {
      return existing.single['idempotency_key']! as String;
    }
    final key = _uuid.v4();
    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('money_attempts', {
      'idempotency_key': key,
      'kind': kind.name,
      // PINs are never persisted. A user re-enters one if a submission must retry.
      'payload': encodedPayload,
      'amount_xaf': amountXaf,
      'fee_xaf': 0,
      'counterparty': counterparty,
      'created_at': now,
      'updated_at': now,
    });
    return key;
  }

  Future<MoneyTransaction> submit(String key, {String? pin}) async {
    final db = await localDatabase.database;
    final rows = await db.query(
      'money_attempts',
      where: 'idempotency_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw const ApiException(
        0,
        'ATTEMPT_NOT_FOUND',
        'This payment attempt has expired.',
      );
    }
    final row = rows.single;
    final kind = MoneyKind.values.byName(row['kind']! as String);
    final payload = Map<String, Object?>.from(
      jsonDecode(row['payload']! as String) as Map,
    );
    if (pin != null) payload['pin'] = pin;
    try {
      final path = switch (kind) {
        MoneyKind.transfer => '/v1/transfers',
        MoneyKind.deposit => '/v1/deposits',
        MoneyKind.withdrawal => '/v1/withdrawals',
      };
      final raw = await apiClient.post(path, payload, idempotencyKey: key);
      final transactionMap = raw['transaction'] is Map<String, dynamic>
          ? Map<String, Object?>.from(raw['transaction'] as Map)
          : Map<String, Object?>.from(raw);
      final transaction = MoneyTransaction.fromMap({
        ...transactionMap,
        'amount_xaf': transactionMap['amount_xaf'] ?? row['amount_xaf'],
        'fee_xaf': transactionMap['fee_xaf'] ?? row['fee_xaf'],
        'counterparty': transactionMap['counterparty'] ?? row['counterparty'],
        'credited_xaf': transactionMap['credited_xaf'] ?? raw['credited_xaf'],
      }, kind);
      if (transaction.id.isEmpty || transaction.status.isEmpty) {
        throw const ApiException(
          0,
          'RESPONSE_INVALID',
          'The server response was incomplete.',
          retryable: true,
        );
      }
      await _save(key, transaction);
      if (transaction.isSuccess) await _refreshAfterSuccess();
      return transaction;
    } on ApiException catch (error) {
      if (!_preserveAttempt(error)) {
        await db.delete(
          'money_attempts',
          where: 'idempotency_key = ?',
          whereArgs: [key],
        );
      }
      rethrow;
    }
  }

  bool _preserveAttempt(ApiException error) =>
      error.retryable ||
      error.code == 'PIN_VERIFICATION_FAILED' ||
      error.code == 'PIN_NOT_SET' ||
      error.code == 'AUTH_REQUIRED' ||
      error.code == 'AUTH_INVALID';

  Future<void> _save(String key, MoneyTransaction transaction) async {
    final db = await localDatabase.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'money_attempts',
      {
        'transaction_id': transaction.id,
        'reference': transaction.reference,
        'status': transaction.status,
        'step': transaction.step,
        'amount_xaf': transaction.amountXaf,
        'fee_xaf': transaction.feeXaf,
        'credited_xaf': transaction.creditedXaf,
        'ussd_hint': transaction.ussdHint,
        'counterparty': transaction.counterparty,
        'error_code': transaction.errorCode,
        'updated_at': now,
      },
      where: 'idempotency_key = ?',
      whereArgs: [key],
    );
    if (!transaction.isPending) {
      await db.delete(
        'money_attempts',
        where: 'idempotency_key = ?',
        whereArgs: [key],
      );
    }
  }

  Future<MoneyTransaction> checkStatus(
    String transactionId,
    MoneyKind kind,
  ) async {
    final raw = await apiClient.get('/v1/transactions/$transactionId');
    final transaction = MoneyTransaction.fromMap(
      Map<String, Object?>.from(raw),
      kind,
    );
    await _savePending(transaction);
    if (transaction.isSuccess) await _refreshAfterSuccess();
    return transaction;
  }

  Future<void> _refreshAfterSuccess() async {
    try {
      await onSuccessfulMoneyAction?.call();
    } catch (_) {
      // The confirmed server result remains valid if a subsequent sync fails.
    }
  }

  Future<MoneyTransaction> poll(
    MoneyTransaction initial, {
    Duration interval = const Duration(seconds: 3),
    Duration maxDuration = const Duration(minutes: 2),
    int? generation,
  }) async {
    final pollGeneration = generation ?? _pollGeneration;
    var current = initial;
    final end = DateTime.now().add(maxDuration);
    while (current.isPending &&
        pollGeneration == _pollGeneration &&
        DateTime.now().isBefore(end)) {
      await Future<void>.delayed(interval);
      if (pollGeneration != _pollGeneration || DateTime.now().isAfter(end)) {
        break;
      }
      try {
        current = await checkStatus(current.id, current.kind);
      } on ApiException catch (error) {
        if (!error.retryable) rethrow;
      }
    }
    return current;
  }

  Future<void> _savePending(MoneyTransaction transaction) async {
    final db = await localDatabase.database;
    if (!transaction.isPending) {
      await db.delete(
        'money_attempts',
        where: 'transaction_id = ?',
        whereArgs: [transaction.id],
      );
      return;
    }
    await db.update(
      'money_attempts',
      {
        'reference': transaction.reference,
        'status': transaction.status,
        'step': transaction.step,
        'amount_xaf': transaction.amountXaf,
        'fee_xaf': transaction.feeXaf,
        'credited_xaf': transaction.creditedXaf,
        'ussd_hint': transaction.ussdHint,
        'error_code': transaction.errorCode,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'transaction_id = ?',
      whereArgs: [transaction.id],
    );
  }

  Future<List<MoneyTransaction>> pendingTransactions() async {
    final db = await localDatabase.database;
    final rows = await db.query(
      'money_attempts',
      where: "status = 'pending' AND transaction_id IS NOT NULL",
      orderBy: 'created_at',
    );
    return rows
        .map(
          (row) => MoneyTransaction.fromMap(
            row,
            MoneyKind.values.byName(row['kind']! as String),
          ),
        )
        .toList();
  }

  Future<void> resumePending() async {
    final generation = _pollGeneration;
    final pending = await pendingTransactions();
    for (final transaction in pending) {
      if (generation != _pollGeneration) return;
      try {
        await poll(transaction, generation: generation);
      } on ApiException {
        // Keep the local pending transaction so the next launch can try again.
      }
    }
  }
}
