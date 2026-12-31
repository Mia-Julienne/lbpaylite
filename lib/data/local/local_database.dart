import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

typedef DatabaseMigration = Future<void> Function(DatabaseExecutor database);

class LocalDatabase {
  LocalDatabase({DatabaseFactory? factory})
    : _factory = factory ?? databaseFactory,
      _path = null;

  LocalDatabase.inMemory({DatabaseFactory? factory})
    : _factory = factory ?? databaseFactory,
      _path = inMemoryDatabasePath;

  static const databaseName = 'lbpay_lite.db';
  static const schemaVersion = 7;

  static final List<DatabaseMigration> migrations = [
    (database) async {
      await database.execute('''
        CREATE TABLE profile (
          id TEXT PRIMARY KEY,
          handle TEXT,
          display_name TEXT
        )
      ''');
      await database.execute('''
        CREATE TABLE balance_snapshot (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          amount_xaf INTEGER NOT NULL,
          as_of TEXT NOT NULL
        )
      ''');
      await database.execute('''
        CREATE TABLE transactions (
          id TEXT PRIMARY KEY,
          counterparty TEXT NOT NULL,
          amount_xaf INTEGER NOT NULL,
          status TEXT NOT NULL DEFAULT 'success',
          note TEXT,
          created_at TEXT NOT NULL,
          server_seq INTEGER
        )
      ''');
      await database.execute(
        'CREATE INDEX transactions_created_at_idx '
        'ON transactions(created_at DESC)',
      );
      await database.execute('''
        CREATE TABLE pay_links (
          id TEXT PRIMARY KEY,
          url TEXT NOT NULL,
          title TEXT,
          amount_xaf INTEGER,
          sync_state TEXT NOT NULL DEFAULT 'synced',
          created_at TEXT NOT NULL
        )
      ''');
      await database.execute('''
        CREATE TABLE outbox (
          client_op_id TEXT PRIMARY KEY,
          type TEXT NOT NULL,
          payload TEXT NOT NULL,
          attempts INTEGER NOT NULL DEFAULT 0,
          last_error TEXT,
          created_at TEXT NOT NULL
        )
      ''');
      await database.execute('''
        CREATE TABLE sync_meta (
          key TEXT PRIMARY KEY,
          value TEXT
        )
      ''');
    },
    (database) async {
      // Version 2 is a complete local mirror of the money data the app reads.
      // Keep the guards because status already existed in some version-1 files.
      await _ensureColumn(
        database,
        'transactions',
        'fee_xaf',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _ensureColumn(
        database,
        'transactions',
        'status',
        "TEXT NOT NULL DEFAULT 'success'",
      );
      await _ensureColumn(database, 'transactions', 'step', 'TEXT');
      await _ensureColumn(database, 'transactions', 'reference', 'TEXT');
      await _ensureColumn(database, 'transactions', 'network', 'TEXT');
      await _createSavingsTables(database);
      await database.execute('''
        CREATE TABLE IF NOT EXISTS pending_money (
          id TEXT PRIMARY KEY,
          kind TEXT NOT NULL,
          idempotency_key TEXT NOT NULL UNIQUE,
          request_json TEXT NOT NULL,
          created_at TEXT NOT NULL
        )
      ''');
    },
    (database) async {
      // These records contain the prepared attempt locally. They are not an
      // offline queue and must never be replayed by the sync engine.
      await _createMoneyAttemptTables(database);
    },
    (database) async {
      // Upgrade databases created by earlier app builds whose v2/v3 steps
      // predate the full mirror. Helpers make this safe for fresh v1 -> v5 too.
      await _ensureColumn(
        database,
        'transactions',
        'fee_xaf',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _ensureColumn(
        database,
        'transactions',
        'status',
        "TEXT NOT NULL DEFAULT 'success'",
      );
      await _ensureColumn(database, 'transactions', 'step', 'TEXT');
      await _ensureColumn(database, 'transactions', 'reference', 'TEXT');
      await _ensureColumn(database, 'transactions', 'network', 'TEXT');
      await _createSavingsTables(database);
      await _createMoneyAttemptTables(database);
    },
    (database) async {
      // Older version-4 databases already have local pot tables, so add the
      // server mirror identifiers without rebuilding or discarding their rows.
      await _ensureColumn(database, 'savings_pots', 'user_id', 'TEXT');
      await _ensureColumn(database, 'savings_pots', 'account_id', 'TEXT');
      await _ensureColumn(database, 'savings_pots', 'server_seq', 'INTEGER');
      await _ensureColumn(database, 'pot_events', 'server_seq', 'INTEGER');
      await _ensureColumn(database, 'pot_events', 'reference', 'TEXT');
      await database.execute('''
        CREATE TABLE IF NOT EXISTS pending_money (
          id TEXT PRIMARY KEY,
          kind TEXT NOT NULL,
          idempotency_key TEXT NOT NULL UNIQUE,
          request_json TEXT NOT NULL,
          created_at TEXT NOT NULL
        )
      ''');
    },
    (database) async {
      await _ensureColumn(database, 'profile', 'email', 'TEXT');
      await _ensureColumn(database, 'profile', 'phone', 'TEXT');
      await _ensureColumn(database, 'profile', 'created_at', 'TEXT');
      await _ensureColumn(
        database,
        'profile',
        'kyc_level',
        'INTEGER NOT NULL DEFAULT 0',
      );
    },
    (database) async {
      await _ensureColumn(
        database,
        'profile',
        'mode',
        "TEXT NOT NULL DEFAULT 'sandbox'",
      );
    },
  ];

  static Future<void> _ensureColumn(
    DatabaseExecutor database,
    String table,
    String column,
    String definition,
  ) async {
    final columns = await database.rawQuery('PRAGMA table_info($table)');
    if (columns.any((row) => row['name'] == column)) return;
    await database.execute('ALTER TABLE $table ADD COLUMN $column $definition');
  }

  static Future<void> _createSavingsTables(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE IF NOT EXISTS savings_pots (
        id TEXT PRIMARY KEY,
        user_id TEXT,
        name TEXT NOT NULL,
        goal_xaf INTEGER NOT NULL CHECK (goal_xaf > 0),
        rhythm TEXT NOT NULL CHECK (rhythm IN ('daily', 'weekly', 'monthly')),
        amount_xaf INTEGER NOT NULL CHECK (amount_xaf > 0),
        penalty_pct INTEGER NOT NULL CHECK (penalty_pct BETWEEN 1 AND 25),
        auto_save INTEGER NOT NULL DEFAULT 0,
        next_due_at TEXT NOT NULL,
        streak INTEGER NOT NULL DEFAULT 0,
        best_streak INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL CHECK (status IN ('active', 'completed', 'closed')),
        account_id TEXT,
        balance_xaf INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        server_seq INTEGER UNIQUE
      )
    ''');
    await database.execute('''
      CREATE TABLE IF NOT EXISTS pot_events (
        id TEXT PRIMARY KEY,
        pot_id TEXT NOT NULL,
        type TEXT NOT NULL CHECK (type IN ('deposit', 'auto_save', 'missed', 'penalty', 'collect', 'quit')),
        amount_xaf INTEGER NOT NULL,
        transaction_id TEXT,
        reference TEXT,
        created_at TEXT NOT NULL,
        server_seq INTEGER UNIQUE
      )
    ''');
    await database.execute(
      'CREATE INDEX IF NOT EXISTS pot_events_pot_created_idx '
      'ON pot_events(pot_id, created_at DESC)',
    );
  }

  static Future<void> _createMoneyAttemptTables(
    DatabaseExecutor database,
  ) async {
    await database.execute('''
      CREATE TABLE IF NOT EXISTS money_attempts (
        idempotency_key TEXT PRIMARY KEY,
        kind TEXT NOT NULL,
        payload TEXT NOT NULL,
        transaction_id TEXT,
        reference TEXT,
        status TEXT NOT NULL DEFAULT 'submitting',
        step TEXT,
        amount_xaf INTEGER NOT NULL,
        fee_xaf INTEGER NOT NULL DEFAULT 0,
        credited_xaf INTEGER,
        ussd_hint TEXT,
        counterparty TEXT,
        error_code TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await database.execute(
      'CREATE INDEX IF NOT EXISTS money_attempts_status_idx '
      'ON money_attempts(status, updated_at)',
    );
    await database.execute('''
      CREATE TABLE IF NOT EXISTS savings_attempts (
        idempotency_key TEXT PRIMARY KEY,
        pot_id TEXT NOT NULL,
        action TEXT NOT NULL,
        payload TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'submitting',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  final DatabaseFactory _factory;
  final String? _path;
  Future<Database>? _database;

  // Opening happens on first repository access, never during construction.
  Future<Database> get database => _database ??= _open();

  Future<Database> _open() async {
    final path =
        _path ?? p.join(await _factory.getDatabasesPath(), databaseName);
    return _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: (db, version) async {
          for (var index = 0; index < version; index++) {
            await migrations[index](db);
          }
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          for (var version = oldVersion + 1; version <= newVersion; version++) {
            await migrations[version - 1](db);
          }
        },
      ),
    );
  }

  Future<void> close() async {
    final opened = _database;
    _database = null;
    if (opened != null) await (await opened).close();
  }

  Future<void> clearAllTables() async {
    final db = await database;
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
    );
    await db.transaction((txn) async {
      for (final row in tables) {
        final name = row['name'] as String?;
        if (name == null) continue;
        final quotedName = '"${name.replaceAll('"', '""')}"';
        await txn.delete(quotedName);
      }
    });
  }
}
