class PlayerAccount {
  const PlayerAccount({
    required this.id,
    required this.name,
    required this.colorValue,
    required this.balanceCents,
    this.avatar = '😀',
    this.position = 0,
    this.laps = 0,
    this.isEliminated = false,
  });

  final String id;
  final String name;
  final int colorValue;
  final int balanceCents;
  final String avatar;
  final int position;
  final int laps;
  final bool isEliminated;

  factory PlayerAccount.fromJson(Map<String, dynamic> json) => PlayerAccount(
        id: json['id'] as String,
        name: json['name'] as String,
        colorValue: json['colorValue'] as int? ?? 0xFF167C5A,
        balanceCents: json['balanceCents'] as int,
        avatar: json['avatar'] as String? ?? '😀',
        position: json['position'] as int? ?? 0,
        laps: json['laps'] as int? ?? 0,
        isEliminated: json['isEliminated'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'colorValue': colorValue,
        'balanceCents': balanceCents,
        'avatar': avatar,
        'position': position,
        'laps': laps,
        'isEliminated': isEliminated,
      };
}

class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.type,
    required this.description,
    required this.amountCents,
    required this.createdAt,
    this.fromPlayerName,
    this.toPlayerName,
    this.balanceBeforeCents,
    this.balanceAfterCents,
  });

  final String id;
  final String type;
  final String description;
  final int amountCents;
  final DateTime createdAt;
  final String? fromPlayerName;
  final String? toPlayerName;
  final int? balanceBeforeCents;
  final int? balanceAfterCents;

  factory LedgerEntry.fromJson(Map<String, dynamic> json) => LedgerEntry(
        id: json['id'] as String,
        type: json['type'] as String,
        description: json['description'] as String,
        amountCents: json['amountCents'] as int,
        createdAt: DateTime.parse(json['createdAt'] as String),
        fromPlayerName: json['fromPlayerName'] as String?,
        toPlayerName: json['toPlayerName'] as String?,
        balanceBeforeCents: json['balanceBeforeCents'] as int?,
        balanceAfterCents: json['balanceAfterCents'] as int?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'description': description,
        'amountCents': amountCents,
        'createdAt': createdAt.toIso8601String(),
        'fromPlayerName': fromPlayerName,
        'toPlayerName': toPlayerName,
        'balanceBeforeCents': balanceBeforeCents,
        'balanceAfterCents': balanceAfterCents,
      };
}

class GameState {
  const GameState({
    required this.gameId,
    required this.name,
    required this.currencySymbol,
    required this.players,
    required this.history,
    required this.version,
    required this.status,
    this.currentRound = 1,
  });

  final String gameId;
  final String name;
  final String currencySymbol;
  final List<PlayerAccount> players;
  final List<LedgerEntry> history;
  final int version;
  final String status;
  final int currentRound;

  factory GameState.fromJson(Map<String, dynamic> json) => GameState(
        gameId: json['gameId'] as String,
        name: json['name'] as String,
        currencySymbol: json['currencySymbol'] as String? ?? 'R\$',
        players: (json['players'] as List<dynamic>)
            .map((e) => PlayerAccount.fromJson(e as Map<String, dynamic>))
            .toList(),
        history: (json['history'] as List<dynamic>? ?? [])
            .map((e) => LedgerEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
        version: json['version'] as int? ?? 0,
        status: json['status'] as String? ?? 'active',
        currentRound: json['currentRound'] as int? ?? 1,
      );

  Map<String, dynamic> toJson() => {
        'gameId': gameId,
        'name': name,
        'currencySymbol': currencySymbol,
        'players': players.map((e) => e.toJson()).toList(),
        'history': history.map((e) => e.toJson()).toList(),
        'version': version,
        'status': status,
        'currentRound': currentRound,
      };
}
