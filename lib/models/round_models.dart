enum PlayerRoundState { pending, completed, skipped }

class RoundPlayerStatus {
  const RoundPlayerStatus(
      {required this.playerId, required this.status, this.reason});
  final String playerId;
  final PlayerRoundState status;
  final String? reason;

  Map<String, dynamic> toJson() => {
        'playerId': playerId,
        'status': status.name,
        'reason': reason,
      };

  factory RoundPlayerStatus.fromJson(Map<String, dynamic> json) =>
      RoundPlayerStatus(
        playerId: json['playerId'] as String,
        status: PlayerRoundState.values.firstWhere(
            (e) => e.name == json['status'],
            orElse: () => PlayerRoundState.pending),
        reason: json['reason'] as String?,
      );
}

class RoundSnapshot {
  const RoundSnapshot({required this.roundNumber, required this.statuses});
  final int roundNumber;
  final List<RoundPlayerStatus> statuses;

  bool get canFinish =>
      statuses.every((item) => item.status != PlayerRoundState.pending);
  Map<String, dynamic> toJson() => {
        'roundNumber': roundNumber,
        'statuses': statuses.map((e) => e.toJson()).toList(),
      };

  factory RoundSnapshot.fromJson(Map<String, dynamic> json) => RoundSnapshot(
        roundNumber: json['roundNumber'] as int,
        statuses: (json['statuses'] as List? ?? [])
            .map((e) =>
                RoundPlayerStatus.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}
