import 'dart:convert';

enum TaxCalculationType {
  fixed,
  balancePercent,
  wealthPercent,
  perProperty,
  propertyCount,
  transactionPercent,
  progressive,
}

enum TaxFrequency { once, everyRound, everyNRounds, financialOperation, manual }

class TaxBracket {
  const TaxBracket({this.upperLimitCents, required this.rateBps});

  final int? upperLimitCents;
  final int rateBps;

  Map<String, dynamic> toJson() => {
        'upperLimitCents': upperLimitCents,
        'rateBps': rateBps,
      };

  factory TaxBracket.fromJson(Map<String, dynamic> json) => TaxBracket(
        upperLimitCents: json['upperLimitCents'] as int?,
        rateBps: json['rateBps'] as int? ?? 0,
      );
}

class TaxConfiguration {
  const TaxConfiguration({
    required this.id,
    required this.gameId,
    required this.name,
    required this.description,
    required this.identifier,
    required this.category,
    required this.calculationType,
    required this.base,
    required this.frequency,
    required this.active,
    required this.amountCents,
    required this.rateBps,
    required this.amountPerPropertyCents,
    required this.propertyThreshold,
    required this.minCents,
    required this.maxCents,
    required this.interval,
    required this.startRound,
    required this.endRound,
    required this.requiresApproval,
    required this.targetPlayerIds,
    required this.exemptPlayerIds,
    required this.brackets,
    required this.createdAt,
    required this.updatedAt,
    this.balanceThresholdCents = 0,
  });

  final String id, gameId, name, description, identifier, category, base;
  final TaxCalculationType calculationType;
  final TaxFrequency frequency;
  final bool active, requiresApproval;
  final int amountCents, rateBps, amountPerPropertyCents, propertyThreshold;
  final int? minCents, maxCents, startRound, endRound, interval;
  final List<String> targetPlayerIds, exemptPlayerIds;
  final List<TaxBracket> brackets;
  final DateTime createdAt, updatedAt;
  final int balanceThresholdCents;

  bool appliesTo(String playerId) =>
      active &&
      !exemptPlayerIds.contains(playerId) &&
      (targetPlayerIds.isEmpty || targetPlayerIds.contains(playerId));

  Map<String, dynamic> toJson() => {
        'id': id,
        'gameId': gameId,
        'name': name,
        'description': description,
        'identifier': identifier,
        'category': category,
        'calculationType': calculationType.name,
        'base': base,
        'frequency': frequency.name,
        'active': active,
        'requiresApproval': requiresApproval,
        'amountCents': amountCents,
        'rateBps': rateBps,
        'amountPerPropertyCents': amountPerPropertyCents,
        'propertyThreshold': propertyThreshold,
        'minCents': minCents,
        'maxCents': maxCents,
        'interval': interval,
        'startRound': startRound,
        'endRound': endRound,
        'targetPlayerIds': targetPlayerIds,
        'exemptPlayerIds': exemptPlayerIds,
        'brackets': brackets.map((e) => e.toJson()).toList(),
        'balanceThresholdCents': balanceThresholdCents,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  String encode() => jsonEncode(toJson());

  factory TaxConfiguration.fromJson(Map<String, dynamic> json) {
    T enumValue<T extends Enum>(List<T> values, String? value, T fallback) =>
        values.firstWhere((e) => e.name == value, orElse: () => fallback);
    return TaxConfiguration(
      id: json['id'] as String,
      gameId: json['gameId'] as String,
      name: json['name'] as String,
      description: json['description'] as String? ?? '',
      identifier: json['identifier'] as String,
      category: json['category'] as String? ?? 'personalizado',
      calculationType: enumValue(TaxCalculationType.values,
          json['calculationType'] as String?, TaxCalculationType.fixed),
      base: json['base'] as String? ?? 'balance',
      frequency: enumValue(TaxFrequency.values, json['frequency'] as String?,
          TaxFrequency.manual),
      active: json['active'] as bool? ?? true,
      requiresApproval: json['requiresApproval'] as bool? ?? true,
      amountCents: json['amountCents'] as int? ?? 0,
      rateBps: json['rateBps'] as int? ?? 0,
      amountPerPropertyCents: json['amountPerPropertyCents'] as int? ?? 0,
      propertyThreshold: json['propertyThreshold'] as int? ?? 0,
      minCents: json['minCents'] as int?,
      maxCents: json['maxCents'] as int?,
      interval: json['interval'] as int?,
      startRound: json['startRound'] as int?,
      endRound: json['endRound'] as int?,
      targetPlayerIds:
          List<String>.from(json['targetPlayerIds'] as List? ?? []),
      exemptPlayerIds:
          List<String>.from(json['exemptPlayerIds'] as List? ?? []),
      brackets: (json['brackets'] as List? ?? [])
          .map((e) => TaxBracket.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      balanceThresholdCents: json['balanceThresholdCents'] as int? ?? 0,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }
}

class TaxAssessment {
  const TaxAssessment({
    required this.id,
    required this.taxId,
    required this.gameId,
    required this.playerId,
    required this.baseValueCents,
    required this.calculatedCents,
    required this.chargedCents,
    required this.status,
    required this.triggerKey,
    required this.roundNumber,
    required this.calculationMemory,
    required this.transactionId,
    required this.createdAt,
    required this.decidedAt,
  });
  final String id,
      taxId,
      gameId,
      playerId,
      status,
      triggerKey,
      calculationMemory;
  final int baseValueCents, calculatedCents, chargedCents;
  final int? roundNumber;
  final String? transactionId;
  final DateTime createdAt;
  final DateTime? decidedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'taxId': taxId,
        'gameId': gameId,
        'playerId': playerId,
        'baseValueCents': baseValueCents,
        'calculatedCents': calculatedCents,
        'chargedCents': chargedCents,
        'status': status,
        'triggerKey': triggerKey,
        'roundNumber': roundNumber,
        'calculationMemory': calculationMemory,
        'transactionId': transactionId,
        'createdAt': createdAt.toIso8601String(),
        'decidedAt': decidedAt?.toIso8601String(),
      };

  factory TaxAssessment.fromJson(Map<String, dynamic> json) => TaxAssessment(
        id: json['id'] as String,
        taxId: json['taxId'] as String,
        gameId: json['gameId'] as String,
        playerId: json['playerId'] as String,
        baseValueCents: json['baseValueCents'] as int,
        calculatedCents: json['calculatedCents'] as int,
        chargedCents: json['chargedCents'] as int,
        status: json['status'] as String,
        triggerKey: json['triggerKey'] as String,
        roundNumber: json['roundNumber'] as int?,
        calculationMemory: json['calculationMemory'] as String,
        transactionId: json['transactionId'] as String?,
        createdAt: DateTime.parse(json['createdAt'] as String),
        decidedAt: json['decidedAt'] == null
            ? null
            : DateTime.parse(json['decidedAt'] as String),
      );
}
