import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../data/game_database.dart';
import '../models/game_state.dart';
import '../models/financial_models.dart';

class GameHistorySummary {
  const GameHistorySummary({
    required this.gameId,
    required this.name,
    required this.status,
    required this.createdAt,
    required this.endedAt,
    required this.winnerName,
    required this.finalBalances,
    required this.transactionCount,
    required this.totalMovedCents,
  });

  final String gameId;
  final String name;
  final String status;
  final DateTime createdAt;
  final DateTime? endedAt;
  final String? winnerName;
  final Map<String, int> finalBalances;
  final int transactionCount;
  final int totalMovedCents;

  Duration get duration => (endedAt ?? DateTime.now()).difference(createdAt);
}

class GameFinancialSummary {
  const GameFinancialSummary({
    required this.finalBalances,
    required this.ranking,
    required this.mostReceived,
    required this.mostSpent,
    required this.largestTransferCents,
    required this.transactionCount,
    required this.bankIssuedCents,
    required this.bankReceivedCents,
    required this.evolution,
    required this.duration,
  });

  final Map<String, int> finalBalances;
  final List<MapEntry<String, int>> ranking;
  final MapEntry<String, int>? mostReceived;
  final MapEntry<String, int>? mostSpent;
  final int largestTransferCents;
  final int transactionCount;
  final int bankIssuedCents;
  final int bankReceivedCents;
  final List<String> evolution;
  final Duration duration;
}

class BankingService {
  BankingService({GameDatabase? database})
      : _database = database ?? GameDatabase.instance;

  final GameDatabase _database;
  final Uuid _uuid = const Uuid();

  Future<void> createGame({
    required String gameId,
    required String name,
    required String currencySymbol,
    required int initialBalanceCents,
    required List<Map<String, dynamic>> players,
    required String hostToken,
  }) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.insert('games', {
        'id': gameId,
        'name': name,
        'currency_symbol': currencySymbol,
        'status': 'active',
        'version': 1,
        'created_at': DateTime.now().toIso8601String(),
        'host_token': hostToken,
      });
      await txn.insert(
          'financial_settings', FinancialSettings(gameId: gameId).toDb());
      final roundId = _uuid.v4();
      final now = DateTime.now().toIso8601String();
      await txn.insert('game_rounds', {
        'id': roundId,
        'game_id': gameId,
        'round_number': 1,
        'status': 'open',
        'started_at': now,
      });
      for (final player in players) {
        await txn.insert('players', {
          'id': player['id'],
          'game_id': gameId,
          'name': player['name'],
          'color_value': player['colorValue'],
          'avatar': player['avatar'] ?? '😀',
          'balance_cents': initialBalanceCents,
          'position': 0,
          'laps': 0,
        });
        await txn.insert('player_round_status', {
          'id': _uuid.v4(),
          'round_id': roundId,
          'game_id': gameId,
          'player_id': player['id'],
          'status': 'pending',
          'updated_at': now,
        });
      }
    });
  }

  Future<GameState?> loadGame(String gameId) async {
    final db = await _database.database;
    final games = await db.query('games', where: 'id = ?', whereArgs: [gameId]);
    if (games.isEmpty) return null;
    return _stateFromDb(db, games.first);
  }

  Future<List<GameHistorySummary>> listGameHistory() async {
    final db = await _database.database;
    final games = await db.query('games', orderBy: 'created_at DESC');
    final result = <GameHistorySummary>[];
    for (final game in games) {
      final players = await db
          .query('players', where: 'game_id = ?', whereArgs: [game['id']]);
      final transactions = await db
          .query('transactions', where: 'game_id = ?', whereArgs: [game['id']]);
      final balances = <String, int>{};
      String? winner;
      var bestBalance = -0x7fffffffffffffff;
      for (final player in players) {
        final name = player['name'] as String;
        final balance = player['balance_cents'] as int;
        balances[name] = balance;
        if (player['status'] != 'eliminated' && balance > bestBalance) {
          bestBalance = balance;
          winner = name;
        }
      }
      result.add(GameHistorySummary(
        gameId: game['id'] as String,
        name: game['name'] as String,
        status: game['status'] as String,
        createdAt: DateTime.parse(game['created_at'] as String),
        endedAt: (game['ended_at'] as String?) == null
            ? null
            : DateTime.parse(game['ended_at'] as String),
        winnerName: winner,
        finalBalances: balances,
        transactionCount: transactions.length,
        totalMovedCents: transactions.fold<int>(
            0, (sum, row) => sum + (row['amount_cents'] as int)),
      ));
    }
    return result;
  }

  Future<GameFinancialSummary> financialSummary(String gameId) async {
    final db = await _database.database;
    final games = await db.query('games',
        columns: ['created_at', 'ended_at'],
        where: 'id = ?',
        whereArgs: [gameId]);
    if (games.isEmpty) throw StateError('Partida não encontrada.');
    final players = await db.query('players',
        columns: ['id', 'name', 'balance_cents'],
        where: 'game_id = ?',
        whereArgs: [gameId]);
    final transactions = await db.query('transactions',
        where: 'game_id = ?', whereArgs: [gameId], orderBy: 'created_at ASC');
    final balances = <String, int>{};
    final names = <String, String>{};
    final received = <String, int>{};
    final spent = <String, int>{};
    for (final player in players) {
      names[player['id'] as String] = player['name'] as String;
      balances[player['name'] as String] = player['balance_cents'] as int;
      received[player['id'] as String] = 0;
      spent[player['id'] as String] = 0;
    }
    var largestTransfer = 0;
    var issued = 0;
    var bankReceived = 0;
    final evolution = <String>[];
    for (final tx in transactions) {
      final amount = tx['amount_cents'] as int;
      final type = tx['type'] as String;
      final from = tx['from_player_id'] as String?;
      final to = tx['to_player_id'] as String?;
      if (type == 'TRANSFER') {
        if (amount > largestTransfer) largestTransfer = amount;
        if (from != null) spent[from] = (spent[from] ?? 0) + amount;
        if (to != null) received[to] = (received[to] ?? 0) + amount;
      } else if (to != null) {
        received[to] = (received[to] ?? 0) + amount;
        if (type != 'INVESTMENT') issued += amount;
      } else if (from != null) {
        spent[from] = (spent[from] ?? 0) + amount;
        if (type != 'INVESTMENT_REDEEM') bankReceived += amount;
      }
      evolution.add('${tx['created_at']}: ${tx['description']} - $amount');
    }
    MapEntry<String, int>? best(Map<String, int> values) {
      if (values.isEmpty) return null;
      final entry = values.entries.reduce((a, b) => a.value >= b.value ? a : b);
      return MapEntry(names[entry.key] ?? entry.key, entry.value);
    }

    final ranking = balances.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final created = DateTime.parse(games.first['created_at'] as String);
    final endedValue = games.first['ended_at'] as String?;
    return GameFinancialSummary(
      finalBalances: balances,
      ranking: ranking,
      mostReceived: best(received),
      mostSpent: best(spent),
      largestTransferCents: largestTransfer,
      transactionCount: transactions.length,
      bankIssuedCents: issued,
      bankReceivedCents: bankReceived,
      evolution: evolution,
      duration:
          (endedValue == null ? DateTime.now() : DateTime.parse(endedValue))
              .difference(created),
    );
  }

  Future<GameState> eliminatePlayer(
      {required String gameId, required String playerId}) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final updated = await txn.update(
          'players',
          {
            'status': 'eliminated',
            'eliminated_at': DateTime.now().toIso8601String(),
          },
          where: 'id = ? AND game_id = ? AND status != ?',
          whereArgs: [playerId, gameId, 'eliminated']);
      if (updated == 0)
        throw StateError('Jogador não encontrado ou já eliminado.');
      await txn.rawUpdate(
          'UPDATE games SET version = version + 1 WHERE id = ?', [gameId]);
    });
    return getState(gameId);
  }

  Future<void> updatePlayerAvatar({
    required String gameId,
    required String playerId,
    required String avatar,
  }) async {
    final db = await _database.database;
    await db.update('players', {'avatar': avatar},
        where: 'id = ? AND game_id = ?', whereArgs: [playerId, gameId]);
  }

  Future<GameState> endGame(String gameId) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final updated = await txn.update(
          'games',
          {
            'status': 'ended',
            'ended_at': DateTime.now().toIso8601String(),
          },
          where: 'id = ? AND status = ?',
          whereArgs: [gameId, 'active']);
      if (updated == 0)
        throw StateError('A partida já está encerrada ou não existe.');
      await txn.rawUpdate(
          'UPDATE games SET version = version + 1 WHERE id = ?', [gameId]);
    });
    return getState(gameId);
  }

  Future<GameState> getState(String gameId) async {
    final db = await _database.database;
    final games = await db.query('games', where: 'id = ?', whereArgs: [gameId]);
    if (games.isEmpty) throw StateError('Partida não encontrada.');
    return _stateFromDb(db, games.first);
  }

  Future<String> hostToken(String gameId) async {
    final db = await _database.database;
    final rows = await db.query('games',
        columns: ['host_token'], where: 'id = ?', whereArgs: [gameId]);
    if (rows.isEmpty) throw StateError('Partida não encontrada.');
    return rows.first['host_token'] as String;
  }

  Future<GameState> _stateFromDb(
      DatabaseExecutor db, Map<String, Object?> game) async {
    final playerRows = await db.query(
      'players',
      where: 'game_id = ?',
      whereArgs: [game['id']],
      orderBy: 'rowid ASC',
    );
    final txRows = await db.query(
      'transactions',
      where: 'game_id = ?',
      whereArgs: [game['id']],
      orderBy: 'created_at DESC',
      limit: 100,
    );
    return GameState(
      gameId: game['id'] as String,
      name: game['name'] as String,
      currencySymbol: game['currency_symbol'] as String,
      version: game['version'] as int,
      status: game['status'] as String,
      currentRound: game['current_round'] as int? ?? 1,
      players: playerRows
          .map((r) => PlayerAccount(
                id: r['id'] as String,
                name: r['name'] as String,
                colorValue: r['color_value'] as int,
                balanceCents: r['balance_cents'] as int,
                avatar: r['avatar'] as String? ?? '😀',
                position: r['position'] as int? ?? 0,
                laps: r['laps'] as int? ?? 0,
                isEliminated:
                    (r['status'] as String? ?? 'active') == 'eliminated',
              ))
          .toList(),
      history: txRows.map((r) {
        final fromId = r['from_player_id'] as String?;
        final toId = r['to_player_id'] as String?;
        String? nameFor(String? id) {
          if (id == null) return null;
          for (final player in playerRows) {
            if (player['id'] == id) return player['name'] as String;
          }
          return null;
        }

        return LedgerEntry(
          id: r['id'] as String,
          type: r['type'] as String,
          description: r['description'] as String,
          amountCents: r['amount_cents'] as int,
          createdAt: DateTime.parse(r['created_at'] as String),
          fromPlayerName: nameFor(fromId),
          toPlayerName: nameFor(toId),
          balanceBeforeCents: r['balance_before_cents'] as int?,
          balanceAfterCents: r['balance_after_cents'] as int?,
        );
      }).toList(),
    );
  }

  Future<GameState> transfer({
    required String gameId,
    required String fromPlayerId,
    required String toPlayerId,
    required int amountCents,
    required String description,
    required String operationId,
  }) async {
    if (amountCents <= 0)
      throw ArgumentError('Informe um valor maior que zero.');
    if (fromPlayerId == toPlayerId)
      throw ArgumentError('Escolha jogadores diferentes.');
    final db = await _database.database;
    await db.transaction((txn) async {
      final gameRows = await txn.query('games',
          columns: ['status'], where: 'id = ?', whereArgs: [gameId]);
      if (gameRows.isEmpty || gameRows.first['status'] != 'active')
        throw StateError('A partida não está ativa.');
      final duplicate = await txn.query(
        'transactions',
        where: 'id = ?',
        whereArgs: [operationId],
      );
      if (duplicate.isNotEmpty) return;

      final from = await txn.query('players',
          where: 'id = ? AND game_id = ?', whereArgs: [fromPlayerId, gameId]);
      final to = await txn.query('players',
          where: 'id = ? AND game_id = ?', whereArgs: [toPlayerId, gameId]);
      if (from.isEmpty || to.isEmpty) throw StateError('Jogador inválido.');
      final balance = from.first['balance_cents'] as int;
      if (balance < amountCents) throw StateError('Saldo insuficiente.');

      await txn.update('players', {'balance_cents': balance - amountCents},
          where: 'id = ?', whereArgs: [fromPlayerId]);
      final targetBalance = to.first['balance_cents'] as int;
      await txn.update(
          'players', {'balance_cents': targetBalance + amountCents},
          where: 'id = ?', whereArgs: [toPlayerId]);
      await txn.insert('transactions', {
        'id': operationId,
        'game_id': gameId,
        'type': 'TRANSFER',
        'description': description,
        'amount_cents': amountCents,
        'from_player_id': fromPlayerId,
        'to_player_id': toPlayerId,
        'created_at': DateTime.now().toIso8601String(),
        'balance_before_cents': balance,
        'balance_after_cents': balance - amountCents,
      });
      await txn.rawUpdate(
          'UPDATE games SET version = version + 1 WHERE id = ?', [gameId]);
    });
    return getState(gameId);
  }

  Future<GameState> bankOperation({
    required String gameId,
    required String playerId,
    required int amountCents,
    required bool credit,
    required String description,
    required String operationId,
    String? transactionType,
    bool allowNegative = false,
  }) async {
    if (amountCents <= 0)
      throw ArgumentError('Informe um valor maior que zero.');
    final db = await _database.database;
    await db.transaction((txn) async {
      final gameRows = await txn.query('games',
          columns: ['status'], where: 'id = ?', whereArgs: [gameId]);
      if (gameRows.isEmpty || gameRows.first['status'] != 'active')
        throw StateError('A partida não está ativa.');
      final duplicate = await txn
          .query('transactions', where: 'id = ?', whereArgs: [operationId]);
      if (duplicate.isNotEmpty) return;
      final rows = await txn.query('players',
          where: 'id = ? AND game_id = ?', whereArgs: [playerId, gameId]);
      if (rows.isEmpty) throw StateError('Jogador inválido.');
      final balance = rows.first['balance_cents'] as int;
      if (!credit && balance < amountCents && !allowNegative)
        throw StateError('Saldo insuficiente.');
      await txn.update(
          'players',
          {
            'balance_cents':
                credit ? balance + amountCents : balance - amountCents
          },
          where: 'id = ?',
          whereArgs: [playerId]);
      await txn.insert('transactions', {
        'id': operationId,
        'game_id': gameId,
        'type': transactionType ?? (credit ? 'BANK_CREDIT' : 'BANK_PAYMENT'),
        'description': description,
        'amount_cents': amountCents,
        'from_player_id': credit ? null : playerId,
        'to_player_id': credit ? playerId : null,
        'created_at': DateTime.now().toIso8601String(),
        'balance_before_cents': balance,
        'balance_after_cents':
            credit ? balance + amountCents : balance - amountCents,
      });
      await txn.rawUpdate(
          'UPDATE games SET version = version + 1 WHERE id = ?', [gameId]);
    });
    return getState(gameId);
  }

  String newOperationId() => _uuid.v4();

  Future<GameState> movePlayer({
    required String gameId,
    required String playerId,
    required int steps,
    required String operationId,
  }) async {
    if (steps < 1 || steps > 12) {
      throw ArgumentError('A movimentação deve ter entre 1 e 12 casas.');
    }
    final db = await _database.database;
    await db.transaction((txn) async {
      final rows = await txn.query('players',
          where: 'id = ? AND game_id = ?', whereArgs: [playerId, gameId]);
      if (rows.isEmpty || rows.first['status'] == 'eliminated') {
        throw StateError('Jogador inválido.');
      }
      final current = rows.first['position'] as int? ?? 0;
      final laps = rows.first['laps'] as int? ?? 0;
      final next = current + steps;
      await txn.update(
          'players', {'position': next % 40, 'laps': laps + (next ~/ 40)},
          where: 'id = ?', whereArgs: [playerId]);
      await txn.rawUpdate(
          'UPDATE games SET version = version + 1 WHERE id = ?', [gameId]);
    });
    return getState(gameId);
  }

  Future<FinancialSettings> getFinancialSettings(String gameId) async {
    final db = await _database.database;
    final rows = await db
        .query('financial_settings', where: 'game_id = ?', whereArgs: [gameId]);
    if (rows.isEmpty) {
      final settings = FinancialSettings(gameId: gameId);
      await db.insert('financial_settings', settings.toDb());
      return settings;
    }
    return FinancialSettings.fromDb(rows.first);
  }

  Future<void> saveFinancialSettings(FinancialSettings settings) async {
    final db = await _database.database;
    await db.insert('financial_settings', settings.toDb(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<InvestmentProduct>> investmentProducts(String gameId) async {
    final db = await _database.database;
    final rows = await db.query('investment_products',
        where: 'game_id = ? AND active = 1',
        whereArgs: [gameId],
        orderBy: 'name');
    return rows
        .map((row) => InvestmentProduct(
            id: row['id'] as String,
            gameId: row['game_id'] as String,
            name: row['name'] as String,
            minimumCents: row['minimum_cents'] as int,
            rateBps: row['rate_bps'] as int,
            termRounds: row['term_rounds'] as int,
            requiresApproval: row['requires_approval'] == 1,
            active: row['active'] == 1))
        .toList();
  }

  Future<void> saveInvestmentProduct(InvestmentProduct product) async {
    if (product.minimumCents <= 0 ||
        product.rateBps < 0 ||
        product.termRounds < 1) {
      throw ArgumentError('Configuração de investimento inválida.');
    }
    final db = await _database.database;
    await db.insert(
        'investment_products',
        {
          'id': product.id,
          'game_id': product.gameId,
          'name': product.name,
          'minimum_cents': product.minimumCents,
          'rate_bps': product.rateBps,
          'term_rounds': product.termRounds,
          'requires_approval': product.requiresApproval ? 1 : 0,
          'active': product.active ? 1 : 0,
        },
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> setInvestmentProductActive(String productId, bool active) async {
    final db = await _database.database;
    await db.update('investment_products', {'active': active ? 1 : 0},
        where: 'id = ?', whereArgs: [productId]);
  }

  Future<List<String>> processLoanRound(String gameId, int roundNumber) async {
    final settings = await getFinancialSettings(gameId);
    if (!settings.loansEnabled || settings.loanAutoDebitRounds < 1) return [];
    final db = await _database.database;
    final loans = await db.query('loans',
        where: "game_id = ? AND status = 'approved'", whereArgs: [gameId]);
    final warnings = <String>[];
    for (final loan in loans) {
      final approvedRound = loan['approved_round'] as int? ?? 1;
      final lastDebit = loan['last_auto_debit_round'] as int? ?? 0;
      if (roundNumber - approvedRound < settings.loanAutoDebitRounds ||
          lastDebit >= roundNumber) continue;
      final remaining =
          (loan['total_due_cents'] as int) - (loan['paid_cents'] as int);
      if (remaining <= 0) continue;
      final installment =
          ((loan['total_due_cents'] as int) / (loan['installments'] as int))
              .ceil();
      final amount = installment > remaining ? remaining : installment;
      await bankOperation(
          gameId: gameId,
          playerId: loan['player_id'] as String,
          amountCents: amount,
          credit: false,
          allowNegative: true,
          description: 'Débito automático de empréstimo',
          operationId: 'loan-auto-${loan['id']}-$roundNumber',
          transactionType: 'LOAN_AUTO_PAYMENT');
      final paid = (loan['paid_cents'] as int) + amount;
      await db.update(
          'loans',
          {
            'paid_cents': paid,
            'last_auto_debit_round': roundNumber,
            'status':
                paid >= (loan['total_due_cents'] as int) ? 'paid' : 'approved',
          },
          where: 'id = ?',
          whereArgs: [loan['id']]);
      final player = await db.query('players',
          columns: ['name', 'balance_cents'],
          where: 'id = ?',
          whereArgs: [loan['player_id']]);
      if (player.isNotEmpty && (player.first['balance_cents'] as int) < 0) {
        warnings.add(
            '${player.first['name']} está com saldo negativo. Sugestões: negociar posses, hipotecar ou encerrar a partida.');
      }
    }
    return warnings.toSet().toList();
  }

  Future<List<FinancialRequest>> pendingRequests(String gameId) async {
    final db = await _database.database;
    final result = <FinancialRequest>[];
    for (final table in ['loans', 'investments', 'reward_requests']) {
      final rows = await db.query(table,
          where: 'game_id = ? AND status = ?',
          whereArgs: [gameId, 'pending'],
          orderBy: 'created_at ASC');
      result.addAll(rows.map((row) => FinancialRequest(
            id: row['id'] as String,
            playerId: row['player_id'] as String,
            type: table == 'loans'
                ? 'LOAN'
                : table == 'investments'
                    ? 'INVESTMENT'
                    : 'ROUND_REWARD',
            amountCents: (row['principal_cents'] ?? row['amount_cents']) as int,
            status: row['status'] as String,
            createdAt: DateTime.parse(row['created_at'] as String),
            description: row['reason'] as String?,
          )));
    }
    return result;
  }

  Future<Map<String, int>> financialTotals(
      {required String gameId, required String playerId}) async {
    final db = await _database.database;
    final loans = await db.query('loans',
        where: 'game_id = ? AND player_id = ? AND status = ?',
        whereArgs: [gameId, playerId, 'approved']);
    final investments = await db.query('investments',
        where: 'game_id = ? AND player_id = ? AND status = ?',
        whereArgs: [gameId, playerId, 'approved']);
    return {
      'debtCents': loans.fold<int>(
          0,
          (sum, row) =>
              sum +
              (row['total_due_cents'] as int) -
              (row['paid_cents'] as int)),
      'investedCents': investments.fold<int>(
          0, (sum, row) => sum + (row['principal_cents'] as int)),
      'returnsCents': investments.fold<int>(
          0,
          (sum, row) =>
              sum +
              (row['expected_cents'] as int) -
              (row['principal_cents'] as int)),
    };
  }

  Future<List<Map<String, Object?>>> activeLoans(
      {required String gameId, required String playerId}) async {
    final db = await _database.database;
    return db.query('loans',
        where: 'game_id = ? AND player_id = ? AND status = ?',
        whereArgs: [gameId, playerId, 'approved'],
        orderBy: 'created_at ASC');
  }

  Future<List<Map<String, Object?>>> activeInvestments(
      {required String gameId, required String playerId}) async {
    final db = await _database.database;
    return db.query('investments',
        where: 'game_id = ? AND player_id = ? AND status = ?',
        whereArgs: [gameId, playerId, 'approved'],
        orderBy: 'created_at ASC');
  }

  Future<void> payLoan(
      {required String loanId,
      required String playerId,
      required int amountCents}) async {
    if (amountCents <= 0)
      throw ArgumentError('Informe um valor maior que zero.');
    final db = await _database.database;
    final rows = await db.query('loans', where: 'id = ?', whereArgs: [loanId]);
    if (rows.isEmpty ||
        rows.first['status'] != 'approved' ||
        rows.first['player_id'] != playerId)
      throw StateError('Empréstimo não está ativo.');
    final row = rows.first;
    final remaining =
        (row['total_due_cents'] as int) - (row['paid_cents'] as int);
    if (amountCents > remaining)
      throw StateError('O pagamento excede o saldo da dívida.');
    final operationId =
        'loan-payment-$loanId-${(row['paid_cents'] as int) + amountCents}';
    await bankOperation(
        gameId: row['game_id'] as String,
        playerId: row['player_id'] as String,
        amountCents: amountCents,
        credit: false,
        description: 'Pagamento de empréstimo',
        operationId: operationId,
        transactionType: 'LOAN_PAYMENT');
    final paid = (row['paid_cents'] as int) + amountCents;
    await db.update(
        'loans',
        {
          'paid_cents': paid,
          'status':
              paid >= (row['total_due_cents'] as int) ? 'paid' : 'approved'
        },
        where: 'id = ?',
        whereArgs: [loanId]);
  }

  Future<String> requestLoan(
      {required String gameId,
      required String playerId,
      required int amountCents,
      required int installments}) async {
    final settings = await getFinancialSettings(gameId);
    if (!settings.loansEnabled)
      throw StateError('Empréstimos desativados nesta partida.');
    if (amountCents < settings.loanMinCents ||
        amountCents > settings.loanMaxCents)
      throw StateError('Valor fora dos limites configurados.');
    if (installments < 1 || installments > settings.loanMaxInstallments)
      throw StateError('Quantidade de parcelas inválida.');
    final id = newOperationId();
    final total = amountCents +
        ((amountCents * settings.loanInterestBps) / 10000).round();
    final db = await _database.database;
    if (!settings.loanAllowWhilePending) {
      final pending = await db.query('loans',
          where: 'game_id = ? AND player_id = ? AND status IN (?, ?)',
          whereArgs: [gameId, playerId, 'pending', 'approved']);
      if (pending.isNotEmpty)
        throw StateError('Já existe uma dívida pendente para este jogador.');
    }
    final gameRound = await db.query('games',
        columns: ['current_round'], where: 'id = ?', whereArgs: [gameId]);
    final approvedRound = gameRound.first['current_round'] as int? ?? 1;
    await db.insert('loans', {
      'id': id,
      'game_id': gameId,
      'player_id': playerId,
      'principal_cents': amountCents,
      'total_due_cents': total,
      'installments': installments,
      'status': settings.loanRequiresApproval ? 'pending' : 'approved',
      'created_at': DateTime.now().toIso8601String(),
      'approved_at': settings.loanRequiresApproval
          ? null
          : DateTime.now().toIso8601String(),
      'approved_round': approvedRound,
      'last_auto_debit_round': 0,
    });
    if (!settings.loanRequiresApproval)
      await _creditLoan(id, gameId, playerId, amountCents);
    return id;
  }

  Future<void> approveLoan(String loanId) async {
    final db = await _database.database;
    final rows = await db.query('loans', where: 'id = ?', whereArgs: [loanId]);
    if (rows.isEmpty || rows.first['status'] != 'pending')
      throw StateError('Solicitação de empréstimo inválida.');
    await db.update(
        'loans',
        {
          'status': 'approved',
          'approved_at': DateTime.now().toIso8601String(),
          'approved_round': (await db.query('games',
                  columns: ['current_round'],
                  where: 'id = ?',
                  whereArgs: [rows.first['game_id']]))
              .first['current_round'],
        },
        where: 'id = ?',
        whereArgs: [loanId]);
    await _creditLoan(
        loanId,
        rows.first['game_id'] as String,
        rows.first['player_id'] as String,
        rows.first['principal_cents'] as int);
  }

  Future<void> rejectLoan(String loanId, {String? reason}) async {
    final db = await _database.database;
    await db.update('loans', {'status': 'rejected'},
        where: 'id = ? AND status = ?', whereArgs: [loanId, 'pending']);
  }

  Future<void> _creditLoan(
      String id, String gameId, String playerId, int amountCents) async {
    await bankOperation(
        gameId: gameId,
        playerId: playerId,
        amountCents: amountCents,
        credit: true,
        description: 'Empréstimo aprovado',
        operationId: 'loan-credit-$id',
        transactionType: 'LOAN_CREDIT');
  }

  Future<String> requestInvestment(
      {required String gameId,
      required String playerId,
      required int amountCents,
      required int days,
      String? productId}) async {
    final settings = await getFinancialSettings(gameId);
    if (!settings.investmentsEnabled)
      throw StateError('Investimentos desativados nesta partida.');
    final db = await _database.database;
    Map<String, Object?>? product;
    if (productId != null) {
      final products = await db.query('investment_products',
          where: 'id = ? AND game_id = ? AND active = 1',
          whereArgs: [productId, gameId]);
      if (products.isEmpty)
        throw StateError('Produto de investimento inválido.');
      product = products.first;
    }
    final minimum = product?['minimum_cents'] as int? ?? 0;
    final rateBps = product?['rate_bps'] as int? ?? settings.investmentRateBps;
    final termRounds = product?['term_rounds'] as int? ?? days;
    final approval = (product?['requires_approval'] as int? ?? 0) == 1 ||
        (product == null && settings.investmentRequiresApproval);
    if (amountCents < minimum)
      throw StateError('Valor abaixo do mínimo deste investimento.');
    if (days <
            (product?['term_rounds'] as int? ?? settings.investmentMinDays) ||
        days > (product?['term_rounds'] as int? ?? settings.investmentMaxDays))
      throw StateError('Prazo fora da configuração da partida.');
    final id = newOperationId();
    final expected =
        amountCents + ((amountCents * rateBps * termRounds) / 10000).round();
    final gameRows = await db.query('games',
        columns: ['current_round'], where: 'id = ?', whereArgs: [gameId]);
    final appliedRound = gameRows.first['current_round'] as int? ?? 1;
    await db.insert('investments', {
      'id': id,
      'game_id': gameId,
      'player_id': playerId,
      'principal_cents': amountCents,
      'expected_cents': expected,
      'rate_bps': rateBps,
      'maturity_at': DateTime.now().add(Duration(days: days)).toIso8601String(),
      'applied_round': appliedRound,
      'maturity_round': appliedRound + days,
      'product_id': productId,
      'status': 'pending',
      'created_at': DateTime.now().toIso8601String()
    });
    if (!approval) await approveInvestment(id);
    return id;
  }

  Future<void> approveInvestment(String investmentId) async {
    final db = await _database.database;
    final rows = await db
        .query('investments', where: 'id = ?', whereArgs: [investmentId]);
    if (rows.isEmpty || rows.first['status'] != 'pending')
      throw StateError('Solicitação de investimento inválida.');
    await bankOperation(
        gameId: rows.first['game_id'] as String,
        playerId: rows.first['player_id'] as String,
        amountCents: rows.first['principal_cents'] as int,
        credit: false,
        description: 'Aplicação de investimento',
        operationId: 'investment-debit-$investmentId',
        transactionType: 'INVESTMENT');
    await db.update('investments', {'status': 'approved'},
        where: 'id = ?', whereArgs: [investmentId]);
  }

  Future<void> rejectInvestment(String investmentId, {String? reason}) async {
    final db = await _database.database;
    await db.update('investments', {'status': 'rejected'},
        where: 'id = ? AND status = ?', whereArgs: [investmentId, 'pending']);
  }

  Future<void> redeemInvestment(String investmentId,
      {String? playerId, int? amountCents}) async {
    final db = await _database.database;
    final rows = await db
        .query('investments', where: 'id = ?', whereArgs: [investmentId]);
    if (rows.isEmpty ||
        rows.first['status'] != 'approved' ||
        (playerId != null && rows.first['player_id'] != playerId))
      throw StateError('Investimento não disponível para resgate.');
    final gameRows = await db.query('games',
        columns: ['current_round'],
        where: 'id = ?',
        whereArgs: [rows.first['game_id']]);
    final currentRound = gameRows.first['current_round'] as int? ?? 1;
    final maturityRound = rows.first['maturity_round'] as int? ?? 1;
    final early = currentRound < maturityRound;
    final settings =
        await getFinancialSettings(rows.first['game_id'] as String);
    if (early && !settings.investmentAllowEarlyRedeem) {
      throw StateError('Investimento ainda não venceu.');
    }
    final gross = rows.first['expected_cents'] as int;
    final requested = amountCents ?? gross;
    if (requested <= 0 || requested > gross) {
      throw StateError(
          'Informe um valor maior que zero e até o saldo disponível.');
    }
    final penalty = early
        ? ((requested * settings.investmentEarlyPenaltyBps) / 10000).round()
        : 0;
    final net = requested - penalty;
    if (early && !settings.investmentAllowEarlyRedeem)
      // Legacy maturity guard is handled above using configurable rules.
      throw StateError('Investimento ainda não venceu.');
    await bankOperation(
        gameId: rows.first['game_id'] as String,
        playerId: rows.first['player_id'] as String,
        amountCents: net,
        credit: true,
        description: early
            ? 'Resgate antecipado de investimento'
            : requested == gross
                ? 'Resgate de investimento com rendimento'
                : 'Resgate parcial de investimento',
        operationId: 'investment-redeem-$investmentId',
        transactionType: 'INVESTMENT_REDEEM');
    if (requested == gross) {
      await db.update(
          'investments',
          {
            'status': 'redeemed',
            'redeemed_at': DateTime.now().toIso8601String()
          },
          where: 'id = ?',
          whereArgs: [investmentId]);
    } else {
      final remainingGross = gross - requested;
      final remainingPrincipal =
          ((rows.first['principal_cents'] as int) * remainingGross / gross)
              .round();
      await db.update(
          'investments',
          {
            'principal_cents': remainingPrincipal,
            'expected_cents': remainingGross,
          },
          where: 'id = ?',
          whereArgs: [investmentId]);
    }
  }

  Future<String> requestRoundReward(
      {required String gameId,
      required String playerId,
      int? roundNumber}) async {
    final settings = await getFinancialSettings(gameId);
    if (!settings.rewardsEnabled)
      throw StateError('Recompensa por volta desativada nesta partida.');
    final db = await _database.database;
    final pending = await db.query('reward_requests',
        where: 'game_id = ? AND player_id = ? AND status = ?',
        whereArgs: [gameId, playerId, 'pending']);
    if (pending.isNotEmpty && !settings.rewardAllowMultiplePending)
      throw StateError('Já existe uma solicitação pendente.');
    final gameRows = await db.query('games',
        columns: ['current_round'], where: 'id = ?', whereArgs: [gameId]);
    final recordedRound = roundNumber ??
        (gameRows.isEmpty ? 1 : gameRows.first['current_round'] as int? ?? 1);
    final id = newOperationId();
    await db.insert('reward_requests', {
      'id': id,
      'game_id': gameId,
      'player_id': playerId,
      'round_number': recordedRound,
      'amount_cents': settings.rewardAmountCents,
      'status': 'pending',
      'created_at': DateTime.now().toIso8601String()
    });
    if (!settings.rewardRequiresApproval) await approveRoundReward(id);
    return id;
  }

  Future<void> approveRoundReward(String requestId) async {
    final db = await _database.database;
    final rows = await db
        .query('reward_requests', where: 'id = ?', whereArgs: [requestId]);
    if (rows.isEmpty || rows.first['status'] != 'pending')
      throw StateError('Solicitação de recompensa inválida.');
    await bankOperation(
        gameId: rows.first['game_id'] as String,
        playerId: rows.first['player_id'] as String,
        amountCents: rows.first['amount_cents'] as int,
        credit: true,
        description: 'Recompensa por volta completa',
        operationId: 'reward-credit-$requestId',
        transactionType: 'ROUND_REWARD');
    await db.update('reward_requests',
        {'status': 'approved', 'decided_at': DateTime.now().toIso8601String()},
        where: 'id = ?', whereArgs: [requestId]);
  }

  Future<void> rejectRoundReward(String requestId, {String? reason}) async {
    final db = await _database.database;
    await db.update(
        'reward_requests',
        {
          'status': 'rejected',
          'reason': reason,
          'decided_at': DateTime.now().toIso8601String()
        },
        where: 'id = ? AND status = ?',
        whereArgs: [requestId, 'pending']);
  }

  Future<String?> deviceForPlayer(String gameId, String playerId) async {
    final db = await _database.database;
    final rows = await db.query('players',
        columns: ['device_id'],
        where: 'id = ? AND game_id = ?',
        whereArgs: [playerId, gameId]);
    return rows.isEmpty ? null : rows.first['device_id'] as String?;
  }

  Future<String?> playerForDevice(String gameId, String deviceId) async {
    final db = await _database.database;
    final rows = await db.query('players',
        columns: ['id'],
        where: 'game_id = ? AND device_id = ?',
        whereArgs: [gameId, deviceId]);
    return rows.isEmpty ? null : rows.first['id'] as String?;
  }

  Future<void> bindDevice(
      {required String gameId,
      required String playerId,
      required String deviceId}) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final occupied = await txn.query('players',
          where: 'game_id = ? AND device_id = ? AND id != ?',
          whereArgs: [gameId, deviceId, playerId]);
      if (occupied.isNotEmpty)
        throw StateError('Este celular já está associado a outro jogador.');
      final changed = await txn.update('players', {'device_id': deviceId},
          where: 'id = ? AND game_id = ?', whereArgs: [playerId, gameId]);
      if (changed == 0) throw StateError('Jogador inválido.');
    });
  }
}
