import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../data/game_database.dart';
import '../models/rule_package_models.dart';
import '../models/tax_models.dart';

class RulePackageService {
  RulePackageService({GameDatabase? database})
      : _database = database ?? GameDatabase.instance;

  final GameDatabase _database;
  final Uuid _uuid = const Uuid();

  Future<List<RulePackage>> list() async {
    final db = await _database.database;
    final rows = await db.query('rule_packages', orderBy: 'updated_at DESC');
    final result = <RulePackage>[];
    for (final row in rows) {
      result.add(await _load(row));
    }
    return result;
  }

  Future<RulePackage> create({
    required String name,
    String description = '',
    String category = 'geral',
    required List<TaxConfiguration> taxes,
    Map<String, dynamic> financialSettings = const {},
  }) async {
    if (name.trim().isEmpty) throw ArgumentError('Informe o nome do pacote.');
    final now = DateTime.now();
    final package = RulePackage(
      id: _uuid.v4(),
      name: name.trim(),
      description: description,
      category: category,
      version: 1,
      active: true,
      favorite: false,
      createdAt: now,
      updatedAt: now,
      taxes: taxes,
      financialSettings: financialSettings,
    );
    await _save(package, 'Criação do pacote');
    return package;
  }

  Future<RulePackage> update(RulePackage package,
      {String changeSummary = 'Atualização'}) async {
    final next = RulePackage(
      id: package.id,
      name: package.name,
      description: package.description,
      category: package.category,
      version: package.version + 1,
      active: package.active,
      favorite: package.favorite,
      createdAt: package.createdAt,
      updatedAt: DateTime.now(),
      taxes: package.taxes,
      financialSettings: package.financialSettings,
    );
    await _save(next, changeSummary);
    return next;
  }

  Future<RulePackage> duplicate(RulePackage source, {String? name}) => create(
      name: name ?? '${source.name} - cópia',
      description: source.description,
      category: source.category,
      taxes: source.taxes,
      financialSettings: source.financialSettings);

  Future<void> delete(String packageId) async {
    final db = await _database.database;
    await db.update('rule_packages', {'active': 0},
        where: 'id = ?', whereArgs: [packageId]);
  }

  Future<void> setFavorite(String packageId, bool favorite) async {
    final db = await _database.database;
    await db.update('rule_packages', {'favorite': favorite ? 1 : 0},
        where: 'id = ?', whereArgs: [packageId]);
  }

  Future<void> applyToGame(
      {required RulePackage package, required String gameId}) async {
    final copiedTaxes = package.taxes
        .map((tax) => TaxConfiguration.fromJson({
              ...tax.toJson(),
              'id': _uuid.v4(),
              'gameId': gameId,
              'createdAt': DateTime.now().toIso8601String(),
              'updatedAt': DateTime.now().toIso8601String(),
            }))
        .toList();
    final db = await _database.database;
    await db.transaction((txn) async {
      for (final tax in copiedTaxes) {
        await txn.insert('tax_configurations', _taxRow(tax));
      }
      await txn.insert(
          'game_rule_configurations',
          {
            'game_id': gameId,
            'package_id': package.id,
            'package_version': package.version,
            'configuration_json': jsonEncode({
              ...package.toJson(),
              'taxes': copiedTaxes.map((e) => e.toJson()).toList()
            }),
            'created_at': DateTime.now().toIso8601String(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<String> exportJson(RulePackage package) async => package.encode();

  Future<RulePackage> importJson(String source) async {
    final decoded = jsonDecode(source);
    if (decoded is! Map || decoded['formatVersion'] != 1) {
      throw const FormatException('Formato de pacote incompatível.');
    }
    final parsed = RulePackage.fromJson(Map<String, dynamic>.from(decoded));
    return create(
        name: parsed.name,
        description: parsed.description,
        category: parsed.category,
        taxes: parsed.taxes,
        financialSettings: parsed.financialSettings);
  }

  Future<RulePackage> _load(Map<String, Object?> row) async {
    final db = await _database.database;
    final versions = await db.query('rule_package_versions',
        where: 'package_id = ? AND version = ?',
        whereArgs: [row['id'], row['version']]);
    final config = versions.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(versions.first['configuration_json'] as String);
    final taxes = (config['taxes'] as List? ?? [])
        .map((e) =>
            TaxConfiguration.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    return RulePackage(
        id: row['id'] as String,
        name: row['name'] as String,
        description: row['description'] as String,
        category: row['category'] as String,
        version: row['version'] as int,
        active: row['active'] == 1,
        favorite: row['favorite'] == 1,
        createdAt: DateTime.parse(row['created_at'] as String),
        updatedAt: DateTime.parse(row['updated_at'] as String),
        taxes: taxes,
        financialSettings: Map<String, dynamic>.from(
            config['financialSettings'] as Map? ?? {}));
  }

  Future<void> _save(RulePackage package, String summary) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.insert(
          'rule_packages',
          {
            'id': package.id,
            'name': package.name,
            'description': package.description,
            'category': package.category,
            'version': package.version,
            'active': package.active ? 1 : 0,
            'favorite': package.favorite ? 1 : 0,
            'created_at': package.createdAt.toIso8601String(),
            'updated_at': package.updatedAt.toIso8601String(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.insert(
          'rule_package_versions',
          {
            'id': _uuid.v4(),
            'package_id': package.id,
            'version': package.version,
            'configuration_json': package.encode(),
            'change_summary': summary,
            'created_at': package.updatedAt.toIso8601String(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Map<String, Object?> _taxRow(TaxConfiguration tax) {
    final json = tax.toJson();
    return {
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
      'brackets': jsonEncode(json['brackets']),
      'created_at': tax.createdAt.toIso8601String(),
      'updated_at': tax.updatedAt.toIso8601String(),
    };
  }
}
