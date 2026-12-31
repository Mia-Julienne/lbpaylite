import 'dart:async';
import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../local/local_database.dart';

class PayLink {
  const PayLink({
    required this.id,
    required this.url,
    required this.createdAt,
    this.title,
    this.amountXaf,
    this.syncState = 'synced',
  });

  final String id;
  final String url;
  final String? title;
  final int? amountXaf;
  final String syncState;
  final DateTime createdAt;

  factory PayLink.fromMap(Map<String, Object?> map) => PayLink(
    id: map['id']! as String,
    url: map['url']! as String,
    title: map['title'] as String?,
    amountXaf: map['amount_xaf'] as int?,
    syncState: map['sync_state']! as String,
    createdAt: DateTime.parse(map['created_at']! as String).toLocal(),
  );
}

class PayLinkRepository {
  PayLinkRepository(this.localDatabase);

  final LocalDatabase localDatabase;
  final _changes = StreamController<void>.broadcast();
  static const _uuid = Uuid();

  Stream<PayLink?> watchCurrent() => _watch(() async {
    final db = await localDatabase.database;
    final rows = await db.query(
      'pay_links',
      orderBy: 'created_at DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : PayLink.fromMap(rows.single);
  }, _changes.stream);

  Future<PayLink> createLocal({
    required String url,
    String? title,
    int? amountXaf,
    DateTime? createdAt,
  }) async {
    final db = await localDatabase.database;
    final now = createdAt ?? DateTime.now();
    final id = _uuid.v4();
    final payLink = PayLink(
      id: id,
      url: url,
      title: title,
      amountXaf: amountXaf,
      syncState: 'pending',
      createdAt: now,
    );
    await db.transaction((txn) async {
      await txn.insert('pay_links', {
        'id': id,
        'url': url,
        'title': title,
        'amount_xaf': amountXaf,
        'sync_state': 'pending',
        'created_at': now.toUtc().toIso8601String(),
      });
      await txn.insert('outbox', {
        'client_op_id': _uuid.v4(),
        'type': 'create_pay_link',
        'payload': jsonEncode({
          'id': id,
          'url': url,
          'title': title,
          'amount_xaf': amountXaf,
        }),
        'created_at': now.toUtc().toIso8601String(),
      });
    });
    _changes.add(null);
    return payLink;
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
