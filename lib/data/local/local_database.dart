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
  static const schemaVersion = 4;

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
      await database.execute('''
        CREATE TABLE money_attempts (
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
        'CREATE INDEX money_attempts_status_idx ON money_attempts(status, updated_at)',
      );
    },
    (database) async {
      await database.execute('''
        CREATE TABLE savings_pots (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          goal_xaf INTEGER NOT NULL,
          rhythm TEXT NOT NULL,
          amount_xaf INTEGER NOT NULL,
          penalty_pct INTEGER NOT NULL,
          auto_save INTEGER NOT NULL DEFAULT 0,
          next_due_at TEXT NOT NULL,
          streak INTEGER NOT NULL DEFAULT 0,
          best_streak INTEGER NOT NULL DEFAULT 0,
          status TEXT NOT NULL,
          balance_xaf INTEGER NOT NULL DEFAULT 0,
          created_at TEXT NOT NULL
        )
      ''');
      await database.execute('''
        CREATE TABLE pot_events (
          id TEXT PRIMARY KEY,
          pot_id TEXT NOT NULL,
          type TEXT NOT NULL,
          amount_xaf INTEGER NOT NULL,
          transaction_id TEXT,
          reference TEXT,
          created_at TEXT NOT NULL
        )
      ''');
      await database.execute(
        'CREATE INDEX pot_events_pot_created_idx ON pot_events(pot_id, created_at DESC)',
      );
      await database.execute('''
        CREATE TABLE savings_attempts (
          idempotency_key TEXT PRIMARY KEY,
          pot_id TEXT NOT NULL,
          action TEXT NOT NULL,
          payload TEXT NOT NULL,
          status TEXT NOT NULL DEFAULT 'submitting',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
    },
    (database) async {
      await database.execute(
        'ALTER TABLE transactions ADD COLUMN fee_xaf INTEGER NOT NULL DEFAULT 0',
      );
      await database.execute('ALTER TABLE transactions ADD COLUMN step TEXT');
      await database.execute(
        'ALTER TABLE transactions ADD COLUMN reference TEXT',
      );
    },
  ];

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
}
