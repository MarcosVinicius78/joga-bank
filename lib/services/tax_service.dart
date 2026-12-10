import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../data/game_database.dart';
import '../models/game_state.dart';
import '../models/tax_models.dart';
import 'banking_service.dart';

class TaxService {
  TaxService({GameDatabase? database, BankingService? banking})
      : _database = database ?? GameDatabase.instance,
        _banking = banking ?? BankingService(database: database);

  final GameDatabase _database;
  final BankingService _banking;
  final Uuid _uuid = const Uuid();

  Future<List<TaxConfiguration>> listTaxes(String gameId) async {
    final db = await _database.database;
    final rows = await db.query('tax_configurations',
        where: 'game_id = ?', whereArgs: [gameId], orderBy: 'name ASC');
    return rows.map(_fromRow).toList();
  }

  Future<void> saveTax(TaxConfiguration tax) async {
    _validate(tax);
    final db = await _database.database;
    await db.insert('tax_configurations', _toRow(tax),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> setActive(String taxId, bool active) async {
    final db = await _database.database;
    await db.update('tax_configurations', {'active': active ? 1 : 0},
        where: 'id = ?', whereArgs: [taxId]);
  }

  Future<void> deleteTax(String taxId) async {
    final db = await _database.database;
    await db.update('tax_configurations', {'active': 0},
        where: 'id = ?', whereArgs: [taxId]);
  }

  Future<List<TaxAssessment>> listAssessments(String gameId,
      {String? playerId}) async {
    final db = await _database.database;
    final rows = await db.query('tax_assessments',
        where:
            playerId == null ? 'game_id = ?' : 'game_id = ? AND player_id = ?',
        whereArgs: playerId == null ? [gameId] : [gameId, playerId],
        orderBy: 'created_at DESC');
    return rows.map(_assessmentFromRow).toList();
  }

  Future<TaxAssessment> assess({
    required TaxConfiguration tax,
    required String playerId,
    required int balanceCents,
    int wealthCents = 0,
    int propertyCount = 0,
    int transactionAmountCents = 0,
    int? roundNumber,
    required String triggerKey,
  }) async {
    if (!tax.appliesTo(playerId)) throw StateError('Imposto não aplicável.');
    if (!_frequencyAllows(tax, roundNumber)) {
      throw StateError('A frequência deste imposto não foi atingida.');
    }
    final base = _baseValue(
        tax, balanceCents, wealthCents, propertyCount, transactionAmountCents);
    if (tax.balanceThresholdCents > 0 && base <= tax.balanceThresholdCents) {
      throw StateError(
          'O jogador ainda não atingiu o valor mínimo do imposto.');
    }
    var amount = _calculate(tax, base, propertyCount);
    if (tax.minCents != null && amount < tax.minCents!) amount = tax.minCents!;
    if (tax.maxCents != null && amount > tax.maxCents!) amount = tax.maxCents!;
    if (amount <= 0)
      throw StateError('O valor calculado do imposto é inválido.');
    final now = DateTime.now();
    final assessment = TaxAssessment(
      id: _uuid.v4(),
      taxId: tax.id,
      gameId: tax.gameId,
      playerId: playerId,
      baseValueCents: base,
      calculatedCents: amount,
      chargedCents: 0,
      status: tax.requiresApproval ? 'pending' : 'processing',
      triggerKey: triggerKey,
      roundNumber: roundNumber,
      calculationMemory:
          '${tax.calculationType.name};base=$base;amount=$amount;properties=$propertyCount',
      transactionId: null,
      createdAt: now,
      decidedAt: null,
    );
    final db = await _database.database;
    try {
      await db.insert('tax_assessments', _assessmentRow(assessment));
    } on DatabaseException catch (error) {
      if (error.isUniqueConstraintError()) {
        throw StateError('Este imposto já foi cobrado nesta ocorrência.');
      }
      rethrow;
    }
    if (!tax.requiresApproval) return approve(assessment.id);
    return assessment;
  }

  Future<TaxAssessment> approve(String assessmentId) async {
    final db = await _database.database;
    final rows = await db.query('tax_assessments',
        where: 'id = ? AND status = ?', whereArgs: [assessmentId, 'pending']);
    if (rows.isEmpty) throw StateError('Cobrança de imposto inválida.');
    final row = rows.first;
    final operationId = 'tax-${row['id']}';
    await _banking.bankOperation(
      gameId: row['game_id'] as String,
      playerId: row['player_id'] as String,
      amountCents: row['calculated_cents'] as int,
      credit: false,
      description: 'Imposto: ${row['tax_id']}',
      operationId: operationId,
      transactionType: 'TAX_PAYMENT',
    );
    await db.update(
        'tax_assessments',
        {
          'status': 'paid',
          'charged_cents': row['calculated_cents'],
          'transaction_id': operationId,
          'decided_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?');
    return _assessmentFromRow((await db.query('tax_assessments',
            where: 'id = ?', whereArgs: [assessmentId]))
        .first);
  }

  Future<void> reject(String assessmentId, {String? reason}) async {
    final db = await _database.database;
    await db.update('tax_assessments',
        {'status': 'rejected', 'calculation_memory': reason ?? 'Rejeitado'},
        where: 'id = ? AND status = ?', whereArgs: [assessmentId, 'pending']);
  }

  Future<Map<String, int>> totals(String gameId) async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT status, COALESCE(SUM(charged_cents), 0) AS total
      FROM tax_assessments WHERE game_id = ? GROUP BY status
    ''', [gameId]);
    return {
      for (final row in rows) row['status'] as String: row['total'] as int
    };
  }

  Future<List<TaxAssessment>> applyTransferTaxes({
    required String gameId,
    required String playerId,
    required int amountCents,
    required String transferId,
    required int balanceCents,
  }) async {
    final taxes = (await listTaxes(gameId))
        .where((tax) => tax.frequency == TaxFrequency.financialOperation)
        .toList();
    final result = <TaxAssessment>[];
    for (final tax in taxes) {
      result.add(await assess(
          tax: tax,
          playerId: playerId,
          balanceCents: balanceCents,
          transactionAmountCents: amountCents,
          triggerKey: 'transfer-$transferId'));
    }
    return result;
  }

  Future<List<TaxAssessment>> applyRoundTaxes({
    required String gameId,
    required int roundNumber,
    required List<PlayerAccount> players,
  }) async {
    final taxes = (await listTaxes(gameId))
        .where((tax) =>
            tax.frequency == TaxFrequency.everyRound ||
            tax.frequency == TaxFrequency.everyNRounds)
        .toList();
    final result = <TaxAssessment>[];
    for (final player in players.where((player) => !player.isEliminated)) {
      for (final tax in taxes) {
        result.add(await assess(
            tax: tax,
            playerId: player.id,
            balanceCents: player.balanceCents,
            roundNumber: roundNumber,
            triggerKey: 'round-$roundNumber'));
      }
    }
    return result;
  }

  int _baseValue(TaxConfiguration tax, int balance, int wealth, int properties,
      int transaction) {
    switch (tax.base) {
      case 'wealth':
        return wealth;
      case 'properties':
        return properties;
      case 'transaction':
        return transaction;
      default:
        return balance;
    }
  }

  int _calculate(TaxConfiguration tax, int base, int propertyCount) {
    switch (tax.calculationType) {
      case TaxCalculationType.fixed:
        return tax.amountCents;
      case TaxCalculationType.balancePercent:
      case TaxCalculationType.wealthPercent:
      case TaxCalculationType.transactionPercent:
        return (base * tax.rateBps / 10000).round();
      case TaxCalculationType.perProperty:
        return propertyCount * tax.amountPerPropertyCents;
      case TaxCalculationType.propertyCount:
        return propertyCount <= tax.propertyThreshold
            ? tax.amountCents
            : tax.amountPerPropertyCents;
      case TaxCalculationType.progressive:
        for (final bracket in tax.brackets) {
          if (bracket.upperLimitCents == null ||
              base <= bracket.upperLimitCents!) {
            return (base * bracket.rateBps / 10000).round();
          }
        }
        return tax.brackets.isEmpty
            ? 0
            : (base * tax.brackets.last.rateBps / 10000).round();
    }
  }

  bool _frequencyAllows(TaxConfiguration tax, int? round) {
    if (tax.frequency == TaxFrequency.manual ||
        tax.frequency == TaxFrequency.financialOperation) return true;
    if (round == null) return false;
    if (tax.startRound != null && round < tax.startRound!) return false;
    if (tax.endRound != null && round > tax.endRound!) return false;
    if (tax.frequency == TaxFrequency.everyNRounds) {
      final interval = tax.interval ?? 1;
      return interval > 0 && round % interval == 0;
    }
    return true;
  }

  void _validate(TaxConfiguration tax) {
    if (tax.name.trim().isEmpty || tax.identifier.trim().isEmpty) {
      throw ArgumentError('Imposto precisa de nome e identificador.');
    }
    if (tax.amountCents < 0 ||
        tax.rateBps < 0 ||
        tax.minCents != null && tax.minCents! < 0) {
      throw ArgumentError('Valores do imposto não podem ser negativos.');
    }
  }

  Map<String, Object?> _toRow(TaxConfiguration tax) => {
        'id': tax.id,
        'game_id': tax.gameId,
        'name': tax.name,
        'description': tax.description,
        'identifier': tax.identifier,
        'category': tax.category,
        'calculation_type': tax.calculationType.name,
        'base': tax.base,
        'frequency': tax.frequency.name,
        'active': tax.active ? 1 : 0,
        'requires_approval': tax.requiresApproval ? 1 : 0,
        'amount_cents': tax.amountCents,
        'rate_bps': tax.rateBps,
        'amount_per_property_cents': tax.amountPerPropertyCents,
        'property_threshold': tax.propertyThreshold,
        'balance_threshold_cents': tax.balanceThresholdCents,
        'min_cents': tax.minCents,
        'max_cents': tax.maxCents,
        'interval': tax.interval,
        'start_round': tax.startRound,
        'end_round': tax.endRound,
        'target_player_ids': jsonEncode(tax.targetPlayerIds),
        'exempt_player_ids': jsonEncode(tax.exemptPlayerIds),
        'brackets': jsonEncode(tax.brackets.map((e) => e.toJson()).toList()),
        'created_at': tax.createdAt.toIso8601String(),
        'updated_at': tax.updatedAt.toIso8601String(),
      };

  TaxConfiguration _fromRow(Map<String, Object?> row) =>
      TaxConfiguration.fromJson({
        'id': row['id'],
        'gameId': row['game_id'],
        'name': row['name'],
        'description': row['description'],
        'identifier': row['identifier'],
        'category': row['category'],
        'calculationType': row['calculation_type'],
        'base': row['base'],
        'frequency': row['frequency'],
        'active': row['active'] == 1,
        'requiresApproval': row['requires_approval'] == 1,
        'amountCents': row['amount_cents'],
        'rateBps': row['rate_bps'],
        'amountPerPropertyCents': row['amount_per_property_cents'],
        'propertyThreshold': row['property_threshold'],
        'balanceThresholdCents': row['balance_threshold_cents'] ?? 0,
        'minCents': row['min_cents'],
        'maxCents': row['max_cents'],
        'interval': row['interval'],
        'startRound': row['start_round'],
        'endRound': row['end_round'],
        'targetPlayerIds': jsonDecode(row['target_player_ids'] as String),
        'exemptPlayerIds': jsonDecode(row['exempt_player_ids'] as String),
        'brackets': jsonDecode(row['brackets'] as String),
        'createdAt': row['created_at'],
        'updatedAt': row['updated_at'],
      });

  Map<String, Object?> _assessmentRow(TaxAssessment a) => {
        'id': a.id,
        'tax_id': a.taxId,
        'game_id': a.gameId,
        'player_id': a.playerId,
        'base_value_cents': a.baseValueCents,
        'calculated_cents': a.calculatedCents,
        'charged_cents': a.chargedCents,
        'status': a.status,
        'trigger_key': a.triggerKey,
        'round_number': a.roundNumber,
        'calculation_memory': a.calculationMemory,
        'transaction_id': a.transactionId,
        'created_at': a.createdAt.toIso8601String(),
        'decided_at': a.decidedAt?.toIso8601String(),
      };

  TaxAssessment _assessmentFromRow(Map<String, Object?> r) => TaxAssessment(
        id: r['id'] as String,
        taxId: r['tax_id'] as String,
        gameId: r['game_id'] as String,
        playerId: r['player_id'] as String,
        baseValueCents: r['base_value_cents'] as int,
        calculatedCents: r['calculated_cents'] as int,
        chargedCents: r['charged_cents'] as int,
        status: r['status'] as String,
        triggerKey: r['trigger_key'] as String,
        roundNumber: r['round_number'] as int?,
        calculationMemory: r['calculation_memory'] as String,
        transactionId: r['transaction_id'] as String?,
        createdAt: DateTime.parse(r['created_at'] as String),
        decidedAt: r['decided_at'] == null
            ? null
            : DateTime.parse(r['decided_at'] as String),
      );
}
