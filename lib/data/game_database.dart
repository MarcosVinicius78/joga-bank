import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class GameDatabase {
  GameDatabase._();
  static final GameDatabase instance = GameDatabase._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final base = await getDatabasesPath();
    _db = await openDatabase(
      p.join(base, 'banco_imobiliario_digital.db'),
      version: 12,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE games (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            currency_symbol TEXT NOT NULL,
            status TEXT NOT NULL,
            current_round INTEGER NOT NULL DEFAULT 1,
            version INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL,
            ended_at TEXT,
            host_token TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE players (
            id TEXT PRIMARY KEY,
            game_id TEXT NOT NULL,
            name TEXT NOT NULL,
            color_value INTEGER NOT NULL,
            avatar TEXT NOT NULL DEFAULT '😀',
            balance_cents INTEGER NOT NULL,
            position INTEGER NOT NULL DEFAULT 0,
            laps INTEGER NOT NULL DEFAULT 0,
            device_id TEXT,
            status TEXT NOT NULL DEFAULT 'active',
            eliminated_at TEXT,
            FOREIGN KEY(game_id) REFERENCES games(id)
          )
        ''');
        await db.execute('''
          CREATE TABLE transactions (
            id TEXT PRIMARY KEY,
            game_id TEXT NOT NULL,
            type TEXT NOT NULL,
            description TEXT NOT NULL,
            amount_cents INTEGER NOT NULL,
            from_player_id TEXT,
            to_player_id TEXT,
            created_at TEXT NOT NULL,
            balance_before_cents INTEGER,
            balance_after_cents INTEGER,
            FOREIGN KEY(game_id) REFERENCES games(id)
          )
        ''');
        await db.execute('CREATE INDEX idx_players_game ON players(game_id)');
        await db.execute(
            'CREATE UNIQUE INDEX idx_players_device ON players(game_id, device_id)');
        await db.execute(
            'CREATE INDEX idx_transactions_game ON transactions(game_id)');
        await _createFinancialTables(db);
        await _createInvestmentProductTable(db);
        await _createRuleTables(db);
        await _createRoundTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE players ADD COLUMN device_id TEXT');
          await db.execute(
              'CREATE UNIQUE INDEX idx_players_device ON players(game_id, device_id)');
        }
        if (oldVersion < 3) {
          await db.execute('ALTER TABLE games ADD COLUMN ended_at TEXT');
          await db.execute(
              "ALTER TABLE players ADD COLUMN status TEXT NOT NULL DEFAULT 'active'");
          await db.execute('ALTER TABLE players ADD COLUMN eliminated_at TEXT');
        }
        if (oldVersion < 4) {
          await db.execute(
              'ALTER TABLE transactions ADD COLUMN balance_before_cents INTEGER');
          await db.execute(
              'ALTER TABLE transactions ADD COLUMN balance_after_cents INTEGER');
          await _createFinancialTables(db);
        }
        if (oldVersion < 5) {
          await db.execute(
              "ALTER TABLE financial_settings ADD COLUMN loan_allow_while_pending INTEGER NOT NULL DEFAULT 0");
          await db.execute(
              "ALTER TABLE financial_settings ADD COLUMN loan_allow_early_payment INTEGER NOT NULL DEFAULT 1");
          await db.execute(
              "ALTER TABLE financial_settings ADD COLUMN loan_penalty_bps INTEGER NOT NULL DEFAULT 0");
          await db.execute(
              "ALTER TABLE financial_settings ADD COLUMN investment_allow_early_redeem INTEGER NOT NULL DEFAULT 0");
          await db.execute(
              "ALTER TABLE financial_settings ADD COLUMN investment_early_penalty_bps INTEGER NOT NULL DEFAULT 0");
        }
        if (oldVersion < 6) {
          await _createRuleTables(db);
        }
        if (oldVersion < 7) {
          await db.execute(
              'ALTER TABLE players ADD COLUMN position INTEGER NOT NULL DEFAULT 0');
          await db.execute(
              'ALTER TABLE players ADD COLUMN laps INTEGER NOT NULL DEFAULT 0');
        }
        if (oldVersion < 8) {
          await db.execute(
              'ALTER TABLE games ADD COLUMN current_round INTEGER NOT NULL DEFAULT 1');
          await _createRoundTables(db);
          await _seedMissingRounds(db);
        }
        if (oldVersion < 9) {
          await db.execute(
              'ALTER TABLE investments ADD COLUMN applied_round INTEGER NOT NULL DEFAULT 1');
          await db.execute(
              'ALTER TABLE investments ADD COLUMN maturity_round INTEGER NOT NULL DEFAULT 1');
        }
        if (oldVersion < 10) {
          await db.execute(
              'ALTER TABLE financial_settings ADD COLUMN loan_auto_debit_rounds INTEGER NOT NULL DEFAULT 0');
          await db.execute(
              'ALTER TABLE loans ADD COLUMN approved_round INTEGER NOT NULL DEFAULT 1');
          await db.execute(
              'ALTER TABLE loans ADD COLUMN last_auto_debit_round INTEGER NOT NULL DEFAULT 0');
          await db
              .execute('ALTER TABLE investments ADD COLUMN product_id TEXT');
          await _createInvestmentProductTable(db);
        }
        if (oldVersion < 11) {
          await db.execute(
              'ALTER TABLE tax_configurations ADD COLUMN balance_threshold_cents INTEGER NOT NULL DEFAULT 0');
        }
        if (oldVersion < 12) {
          await db.execute(
              "ALTER TABLE players ADD COLUMN avatar TEXT NOT NULL DEFAULT '😀'");
        }
      },
    );
    await _db!.execute('PRAGMA foreign_keys = ON');
    return _db!;
  }

  static Future<void> _createFinancialTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS financial_settings (
        game_id TEXT PRIMARY KEY,
        loans_enabled INTEGER NOT NULL DEFAULT 0,
        loan_min_cents INTEGER NOT NULL DEFAULT 0,
        loan_max_cents INTEGER NOT NULL DEFAULT 0,
        loan_interest_bps INTEGER NOT NULL DEFAULT 0,
        loan_max_installments INTEGER NOT NULL DEFAULT 1,
        loan_requires_approval INTEGER NOT NULL DEFAULT 1,
        loan_allow_while_pending INTEGER NOT NULL DEFAULT 0,
        loan_allow_early_payment INTEGER NOT NULL DEFAULT 1,
        loan_penalty_bps INTEGER NOT NULL DEFAULT 0,
        loan_auto_debit_rounds INTEGER NOT NULL DEFAULT 0,
        investments_enabled INTEGER NOT NULL DEFAULT 0,
        investment_rate_bps INTEGER NOT NULL DEFAULT 0,
        investment_min_days INTEGER NOT NULL DEFAULT 1,
        investment_max_days INTEGER NOT NULL DEFAULT 1,
        investment_requires_approval INTEGER NOT NULL DEFAULT 0,
        investment_allow_early_redeem INTEGER NOT NULL DEFAULT 0,
        investment_early_penalty_bps INTEGER NOT NULL DEFAULT 0,
        rewards_enabled INTEGER NOT NULL DEFAULT 0,
        reward_amount_cents INTEGER NOT NULL DEFAULT 0,
        reward_rounds_required INTEGER NOT NULL DEFAULT 1,
        reward_requires_approval INTEGER NOT NULL DEFAULT 1,
        reward_allow_multiple_pending INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY(game_id) REFERENCES games(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS loans (
        id TEXT PRIMARY KEY, game_id TEXT NOT NULL, player_id TEXT NOT NULL,
        principal_cents INTEGER NOT NULL, total_due_cents INTEGER NOT NULL,
        installments INTEGER NOT NULL, paid_cents INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL, created_at TEXT NOT NULL, approved_at TEXT,
        approved_round INTEGER NOT NULL DEFAULT 1, last_auto_debit_round INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY(game_id) REFERENCES games(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS investments (
        id TEXT PRIMARY KEY, game_id TEXT NOT NULL, player_id TEXT NOT NULL,
        principal_cents INTEGER NOT NULL, expected_cents INTEGER NOT NULL,
        rate_bps INTEGER NOT NULL, maturity_at TEXT NOT NULL,
        applied_round INTEGER NOT NULL DEFAULT 1, maturity_round INTEGER NOT NULL DEFAULT 1, product_id TEXT,
        status TEXT NOT NULL, created_at TEXT NOT NULL, redeemed_at TEXT,
        FOREIGN KEY(game_id) REFERENCES games(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS reward_requests (
        id TEXT PRIMARY KEY, game_id TEXT NOT NULL, player_id TEXT NOT NULL,
        round_number INTEGER NOT NULL, amount_cents INTEGER NOT NULL,
        status TEXT NOT NULL, reason TEXT, created_at TEXT NOT NULL,
        decided_at TEXT, FOREIGN KEY(game_id) REFERENCES games(id)
      )
    ''');
    await db
        .execute('CREATE INDEX IF NOT EXISTS idx_loans_game ON loans(game_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_investments_game ON investments(game_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_rewards_game ON reward_requests(game_id)');
  }

  static Future<void> _createInvestmentProductTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS investment_products (
        id TEXT PRIMARY KEY, game_id TEXT NOT NULL, name TEXT NOT NULL,
        minimum_cents INTEGER NOT NULL, rate_bps INTEGER NOT NULL,
        term_rounds INTEGER NOT NULL, requires_approval INTEGER NOT NULL,
        active INTEGER NOT NULL, UNIQUE(game_id, name),
        FOREIGN KEY(game_id) REFERENCES games(id)
      )
    ''');
  }

  static Future<void> _createRuleTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS tax_configurations (
        id TEXT PRIMARY KEY, game_id TEXT NOT NULL, name TEXT NOT NULL,
        description TEXT NOT NULL, identifier TEXT NOT NULL, category TEXT NOT NULL,
        calculation_type TEXT NOT NULL, base TEXT NOT NULL, frequency TEXT NOT NULL,
        active INTEGER NOT NULL, requires_approval INTEGER NOT NULL,
        amount_cents INTEGER NOT NULL, rate_bps INTEGER NOT NULL,
        amount_per_property_cents INTEGER NOT NULL, property_threshold INTEGER NOT NULL,
        balance_threshold_cents INTEGER NOT NULL DEFAULT 0,
        min_cents INTEGER, max_cents INTEGER, interval INTEGER,
        start_round INTEGER, end_round INTEGER, target_player_ids TEXT NOT NULL,
        exempt_player_ids TEXT NOT NULL, brackets TEXT NOT NULL,
        created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
        UNIQUE(game_id, identifier), FOREIGN KEY(game_id) REFERENCES games(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS tax_assessments (
        id TEXT PRIMARY KEY, tax_id TEXT NOT NULL, game_id TEXT NOT NULL,
        player_id TEXT NOT NULL, base_value_cents INTEGER NOT NULL,
        calculated_cents INTEGER NOT NULL, charged_cents INTEGER NOT NULL,
        status TEXT NOT NULL, trigger_key TEXT NOT NULL, round_number INTEGER,
        calculation_memory TEXT NOT NULL, transaction_id TEXT, created_at TEXT NOT NULL,
        decided_at TEXT, UNIQUE(tax_id, player_id, trigger_key),
        FOREIGN KEY(tax_id) REFERENCES tax_configurations(id),
        FOREIGN KEY(game_id) REFERENCES games(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS rule_packages (
        id TEXT PRIMARY KEY, name TEXT NOT NULL, description TEXT NOT NULL,
        category TEXT NOT NULL, version INTEGER NOT NULL, active INTEGER NOT NULL,
        favorite INTEGER NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS rule_package_versions (
        id TEXT PRIMARY KEY, package_id TEXT NOT NULL, version INTEGER NOT NULL,
        configuration_json TEXT NOT NULL, change_summary TEXT NOT NULL,
        created_at TEXT NOT NULL, UNIQUE(package_id, version),
        FOREIGN KEY(package_id) REFERENCES rule_packages(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS game_rule_configurations (
        game_id TEXT PRIMARY KEY, package_id TEXT, package_version INTEGER,
        configuration_json TEXT NOT NULL, created_at TEXT NOT NULL,
        FOREIGN KEY(game_id) REFERENCES games(id)
      )
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_taxes_game ON tax_configurations(game_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_assessments_game ON tax_assessments(game_id)');
  }

  static Future<void> _createRoundTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS game_rounds (
        id TEXT PRIMARY KEY, game_id TEXT NOT NULL, round_number INTEGER NOT NULL,
        status TEXT NOT NULL, started_at TEXT NOT NULL, completed_at TEXT,
        UNIQUE(game_id, round_number), FOREIGN KEY(game_id) REFERENCES games(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS player_round_status (
        id TEXT PRIMARY KEY, round_id TEXT NOT NULL, game_id TEXT NOT NULL,
        player_id TEXT NOT NULL, status TEXT NOT NULL, reason TEXT,
        updated_at TEXT NOT NULL, UNIQUE(round_id, player_id),
        FOREIGN KEY(round_id) REFERENCES game_rounds(id), FOREIGN KEY(game_id) REFERENCES games(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS round_events (
        id TEXT PRIMARY KEY, game_id TEXT NOT NULL, round_number INTEGER NOT NULL,
        player_id TEXT, previous_status TEXT, new_status TEXT, reason TEXT,
        event_type TEXT NOT NULL, created_at TEXT NOT NULL
      )
    ''');
  }

  static Future<void> _seedMissingRounds(DatabaseExecutor db) async {
    final games = await db.query('games');
    for (final game in games) {
      final existing = await db
          .query('game_rounds', where: 'game_id = ?', whereArgs: [game['id']]);
      if (existing.isNotEmpty) continue;
      final gameId = game['id'] as String;
      final roundId = 'migration-$gameId-1';
      final now = DateTime.now().toIso8601String();
      await db.insert('game_rounds', {
        'id': roundId,
        'game_id': gameId,
        'round_number': 1,
        'status': 'open',
        'started_at': now,
      });
      final players = await db.query('players',
          columns: ['id'], where: 'game_id = ?', whereArgs: [gameId]);
      for (final player in players) {
        await db.insert('player_round_status', {
          'id': 'migration-$gameId-${player['id']}-1',
          'round_id': roundId,
          'game_id': gameId,
          'player_id': player['id'],
          'status': 'pending',
          'updated_at': now,
        });
      }
    }
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
