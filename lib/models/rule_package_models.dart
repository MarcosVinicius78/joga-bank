import 'dart:convert';

import 'tax_models.dart';

class RulePackage {
  const RulePackage({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.version,
    required this.active,
    required this.favorite,
    required this.createdAt,
    required this.updatedAt,
    required this.taxes,
    required this.financialSettings,
  });

  final String id, name, description, category;
  final int version;
  final bool active, favorite;
  final DateTime createdAt, updatedAt;
  final List<TaxConfiguration> taxes;
  final Map<String, dynamic> financialSettings;

  Map<String, dynamic> toJson() => {
        'formatVersion': 1,
        'id': id,
        'name': name,
        'description': description,
        'category': category,
        'version': version,
        'active': active,
        'favorite': favorite,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'taxes': taxes.map((tax) => tax.toJson()).toList(),
        'financialSettings': financialSettings,
      };

  String encode() => const JsonEncoder.withIndent('  ').convert(toJson());

  factory RulePackage.fromJson(Map<String, dynamic> json) => RulePackage(
        id: json['id'] as String,
        name: json['name'] as String,
        description: json['description'] as String? ?? '',
        category: json['category'] as String? ?? 'geral',
        version: json['version'] as int? ?? 1,
        active: json['active'] as bool? ?? true,
        favorite: json['favorite'] as bool? ?? false,
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
        taxes: (json['taxes'] as List? ?? [])
            .map((e) =>
                TaxConfiguration.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        financialSettings:
            Map<String, dynamic>.from(json['financialSettings'] as Map? ?? {}),
      );
}
