import 'dart:async';

import 'package:sqflite/sqflite.dart';

import '../local/local_database.dart';
import '../remote/api_client.dart';

class LocalProfile {
  const LocalProfile({
    required this.id,
    required this.handle,
    required this.displayName,
    required this.email,
    required this.phone,
    required this.createdAt,
    required this.kycLevel,
    this.mode = 'sandbox',
  });

  final String id;
  final String handle;
  final String displayName;
  final String email;
  final String phone;
  final DateTime createdAt;
  final int kycLevel;
  final String mode;

  factory LocalProfile.fromMap(Map<String, Object?> row) => LocalProfile(
    id: row['id']! as String,
    handle: row['handle'] as String? ?? '',
    displayName: row['display_name'] as String? ?? '',
    email: row['email'] as String? ?? '',
    phone: row['phone'] as String? ?? '',
    createdAt:
        DateTime.tryParse(row['created_at'] as String? ?? '')?.toLocal() ??
        DateTime.fromMillisecondsSinceEpoch(0),
    kycLevel: row['kyc_level'] as int? ?? 0,
    mode: row['mode'] as String? ?? 'sandbox',
  );
}

class ProfileRepository {
  ProfileRepository(this.localDatabase, this.apiClient);

  final LocalDatabase localDatabase;
  final ApiClient apiClient;
  final _changes = StreamController<void>.broadcast();

  Stream<LocalProfile?> watchProfile() => _watch(() async {
    final db = await localDatabase.database;
    final rows = await db.query('profile', limit: 1);
    return rows.isEmpty ? null : LocalProfile.fromMap(rows.single);
  }, _changes.stream);

  Future<LocalProfile?> readProfile() async {
    final db = await localDatabase.database;
    final rows = await db.query('profile', limit: 1);
    return rows.isEmpty ? null : LocalProfile.fromMap(rows.single);
  }

  Future<void> refreshFromServer() async {
    final response = await apiClient.get('/v1/me');
    final rawProfile = response['profile'];
    if (rawProfile is! Map) {
      throw const ApiException(
        0,
        'RESPONSE_INVALID',
        'The profile response was incomplete.',
        retryable: true,
      );
    }
    final profile = Map<String, Object?>.from(rawProfile);
    final id = profile['id'];
    final handle = profile['handle'];
    final displayName = profile['display_name'] as String? ?? '';
    final email = profile['email'];
    final phone = profile['phone'];
    final createdAt = profile['created_at'];
    final kycLevel = response['kyc_level'];
    final mode = response['mode'];
    if (id is! String ||
        handle is! String ||
        email is! String ||
        phone is! String ||
        createdAt is! String ||
        kycLevel is! num ||
        (mode != 'sandbox' && mode != 'live')) {
      throw const ApiException(
        0,
        'RESPONSE_INVALID',
        'The profile response was incomplete.',
        retryable: true,
      );
    }
    await upsert(
      LocalProfile(
        id: id,
        handle: handle,
        displayName: displayName,
        email: email,
        phone: phone,
        createdAt: DateTime.parse(createdAt),
        kycLevel: kycLevel.toInt(),
        mode: mode as String,
      ),
    );
  }

  Future<void> upsert(LocalProfile profile) async {
    final db = await localDatabase.database;
    await db.insert('profile', {
      'id': profile.id,
      'handle': profile.handle,
      'display_name': profile.displayName,
      'email': profile.email,
      'phone': profile.phone,
      'created_at': profile.createdAt.toUtc().toIso8601String(),
      'kyc_level': profile.kycLevel,
      'mode': profile.mode,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _changes.add(null);
  }

  Future<int> unsentChangesCount() async {
    final db = await localDatabase.database;
    final rows = await db.rawQuery('SELECT COUNT(*) AS count FROM outbox');
    return Sqflite.firstIntValue(rows) ?? 0;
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
