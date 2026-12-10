import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../data/game_database.dart';
import '../models/round_models.dart';

class RoundService {
  RoundService({GameDatabase? database})
      : _database = database ?? GameDatabase.instance;
  final GameDatabase _database;
  final Uuid _uuid = const Uuid();

  Future<RoundSnapshot> current(String gameId) async {
    final db = await _database.database;
    final game = await db.query('games',
        columns: ['current_round'], where: 'id = ?', whereArgs: [gameId]);
    if (game.isEmpty) throw StateError('Partida não encontrada.');
    final round = game.first['current_round'] as int? ?? 1;
    final rows = await db.rawQuery('''
      SELECT prs.player_id, prs.status, prs.reason
      FROM player_round_status prs JOIN game_rounds gr ON gr.id = prs.round_id
      WHERE prs.game_id = ? AND gr.round_number = ?
    ''', [gameId, round]);
    return RoundSnapshot(
        roundNumber: round,
        statuses: rows
            .map((row) => RoundPlayerStatus(
                  playerId: row['player_id'] as String,
                  status: PlayerRoundState.values.firstWhere(
                      (e) => e.name == row['status'],
                      orElse: () => PlayerRoundState.pending),
                  reason: row['reason'] as String?,
                ))
            .toList());
  }

  Future<void> setPlayerStatus(
      {required String gameId,
      required String playerId,
      required PlayerRoundState status,
      String? reason,
      String? adminId}) async {
    if (status == PlayerRoundState.skipped &&
        (reason == null || reason.trim().isEmpty)) {
      throw ArgumentError('Informe uma justificativa para dispensar a jogada.');
    }
    final db = await _database.database;
    await db.transaction((txn) async {
      final round = await _roundRow(txn, gameId);
      final current = await txn.query('player_round_status',
          where: 'round_id = ? AND player_id = ?',
          whereArgs: [round['id'], playerId]);
      if (current.isEmpty)
        throw StateError('Jogador não participa da rodada atual.');
      final old = current.first['status'] as String;
      await txn.update(
          'player_round_status',
          {
            'status': status.name,
            'reason': reason,
            'updated_at': DateTime.now().toIso8601String()
          },
          where: 'round_id = ? AND player_id = ?',
          whereArgs: [round['id'], playerId]);
      await txn.insert('round_events', {
        'id': _uuid.v4(),
        'game_id': gameId,
        'round_number': round['round_number'],
        'player_id': playerId,
        'previous_status': old,
        'new_status': status.name,
        'reason': reason ?? adminId,
        'event_type': 'PLAYER_STATUS_CHANGED',
        'created_at': DateTime.now().toIso8601String()
      });
    });
  }

  Future<RoundSnapshot> finish(String gameId, {String? adminId}) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final gameRows = await txn.query('games',
          columns: ['status', 'current_round'],
          where: 'id = ?',
          whereArgs: [gameId]);
      if (gameRows.isEmpty) throw StateError('Partida não encontrada.');
      if (gameRows.first['status'] != 'active')
        throw StateError('A partida não está ativa.');
      final round = await _roundRow(txn, gameId);
      final pending = await txn.rawQuery('''
        SELECT prs.player_id FROM player_round_status prs
        JOIN players p ON p.id = prs.player_id
        WHERE prs.round_id = ? AND prs.status = 'pending' AND p.status = 'active'
      ''', [round['id']]);
      if (pending.isNotEmpty) throw StateError('Ainda há jogadores pendentes.');
      final next = (round['round_number'] as int) + 1;
      await txn.update(
          'game_rounds',
          {
            'status': 'completed',
            'completed_at': DateTime.now().toIso8601String()
          },
          where: 'id = ?',
          whereArgs: [round['id']]);
      final nextId = _uuid.v4();
      final now = DateTime.now().toIso8601String();
      await txn.insert('game_rounds', {
        'id': nextId,
        'game_id': gameId,
        'round_number': next,
        'status': 'open',
        'started_at': now
      });
      final players = await txn.query('players',
          columns: ['id'],
          where: 'game_id = ? AND status = ?',
          whereArgs: [gameId, 'active']);
      for (final player in players) {
        await txn.insert('player_round_status', {
          'id': _uuid.v4(),
          'round_id': nextId,
          'game_id': gameId,
          'player_id': player['id'],
          'status': 'pending',
          'updated_at': now
        });
      }
      await txn.rawUpdate(
          'UPDATE games SET current_round = ?, version = version + 1 WHERE id = ?',
          [next, gameId]);
      await txn.insert('round_events', {
        'id': _uuid.v4(),
        'game_id': gameId,
        'round_number': round['round_number'],
        'event_type': 'ROUND_FINISHED',
        'reason': adminId,
        'created_at': now
      });
    });
    return current(gameId);
  }

  Future<Map<String, Object?>> _roundRow(
      DatabaseExecutor db, String gameId) async {
    final rows = await db.rawQuery(
        '''SELECT gr.* FROM game_rounds gr JOIN games g ON g.current_round = gr.round_number AND g.id = gr.game_id WHERE gr.game_id = ? AND gr.status = 'open' LIMIT 1''',
        [gameId]);
    if (rows.isEmpty) throw StateError('Rodada atual não encontrada.');
    return rows.first;
  }
}
