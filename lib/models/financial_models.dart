class FinancialSettings {
  const FinancialSettings({
    required this.gameId,
    this.loansEnabled = false,
    this.loanMinCents = 0,
    this.loanMaxCents = 0,
    this.loanInterestBps = 0,
    this.loanMaxInstallments = 1,
    this.loanRequiresApproval = true,
    this.loanAllowWhilePending = false,
    this.loanAllowEarlyPayment = true,
    this.loanPenaltyBps = 0,
    this.loanAutoDebitRounds = 0,
    this.investmentsEnabled = false,
    this.investmentRateBps = 0,
    this.investmentMinDays = 1,
    this.investmentMaxDays = 1,
    this.investmentRequiresApproval = false,
    this.investmentAllowEarlyRedeem = false,
    this.investmentEarlyPenaltyBps = 0,
    this.rewardsEnabled = false,
    this.rewardAmountCents = 0,
    this.rewardRoundsRequired = 1,
    this.rewardRequiresApproval = true,
    this.rewardAllowMultiplePending = false,
  });

  final String gameId;
  final bool loansEnabled;
  final int loanMinCents;
  final int loanMaxCents;
  final int loanInterestBps;
  final int loanMaxInstallments;
  final bool loanRequiresApproval;
  final bool loanAllowWhilePending;
  final bool loanAllowEarlyPayment;
  final int loanPenaltyBps;
  final int loanAutoDebitRounds;
  final bool investmentsEnabled;
  final int investmentRateBps;
  final int investmentMinDays;
  final int investmentMaxDays;
  final bool investmentRequiresApproval;
  final bool investmentAllowEarlyRedeem;
  final int investmentEarlyPenaltyBps;
  final bool rewardsEnabled;
  final int rewardAmountCents;
  final int rewardRoundsRequired;
  final bool rewardRequiresApproval;
  final bool rewardAllowMultiplePending;

  Map<String, Object?> toDb() => {
        'game_id': gameId,
        'loans_enabled': loansEnabled ? 1 : 0,
        'loan_min_cents': loanMinCents,
        'loan_max_cents': loanMaxCents,
        'loan_interest_bps': loanInterestBps,
        'loan_max_installments': loanMaxInstallments,
        'loan_requires_approval': loanRequiresApproval ? 1 : 0,
        'loan_allow_while_pending': loanAllowWhilePending ? 1 : 0,
        'loan_allow_early_payment': loanAllowEarlyPayment ? 1 : 0,
        'loan_penalty_bps': loanPenaltyBps,
        'loan_auto_debit_rounds': loanAutoDebitRounds,
        'investments_enabled': investmentsEnabled ? 1 : 0,
        'investment_rate_bps': investmentRateBps,
        'investment_min_days': investmentMinDays,
        'investment_max_days': investmentMaxDays,
        'investment_requires_approval': investmentRequiresApproval ? 1 : 0,
        'investment_allow_early_redeem': investmentAllowEarlyRedeem ? 1 : 0,
        'investment_early_penalty_bps': investmentEarlyPenaltyBps,
        'rewards_enabled': rewardsEnabled ? 1 : 0,
        'reward_amount_cents': rewardAmountCents,
        'reward_rounds_required': rewardRoundsRequired,
        'reward_requires_approval': rewardRequiresApproval ? 1 : 0,
        'reward_allow_multiple_pending': rewardAllowMultiplePending ? 1 : 0,
      };

  factory FinancialSettings.fromDb(Map<String, Object?> row) =>
      FinancialSettings(
        gameId: row['game_id'] as String,
        loansEnabled: row['loans_enabled'] == 1,
        loanMinCents: row['loan_min_cents'] as int? ?? 0,
        loanMaxCents: row['loan_max_cents'] as int? ?? 0,
        loanInterestBps: row['loan_interest_bps'] as int? ?? 0,
        loanMaxInstallments: row['loan_max_installments'] as int? ?? 1,
        loanRequiresApproval: row['loan_requires_approval'] != 0,
        loanAllowWhilePending: row['loan_allow_while_pending'] == 1,
        loanAllowEarlyPayment: row['loan_allow_early_payment'] != 0,
        loanPenaltyBps: row['loan_penalty_bps'] as int? ?? 0,
        loanAutoDebitRounds: row['loan_auto_debit_rounds'] as int? ?? 0,
        investmentsEnabled: row['investments_enabled'] == 1,
        investmentRateBps: row['investment_rate_bps'] as int? ?? 0,
        investmentMinDays: row['investment_min_days'] as int? ?? 1,
        investmentMaxDays: row['investment_max_days'] as int? ?? 1,
        investmentRequiresApproval: row['investment_requires_approval'] == 1,
        investmentAllowEarlyRedeem: row['investment_allow_early_redeem'] == 1,
        investmentEarlyPenaltyBps:
            row['investment_early_penalty_bps'] as int? ?? 0,
        rewardsEnabled: row['rewards_enabled'] == 1,
        rewardAmountCents: row['reward_amount_cents'] as int? ?? 0,
        rewardRoundsRequired: row['reward_rounds_required'] as int? ?? 1,
        rewardRequiresApproval: row['reward_requires_approval'] != 0,
        rewardAllowMultiplePending: row['reward_allow_multiple_pending'] == 1,
      );
}

class InvestmentProduct {
  const InvestmentProduct({
    required this.id,
    required this.gameId,
    required this.name,
    required this.minimumCents,
    required this.rateBps,
    required this.termRounds,
    required this.requiresApproval,
    required this.active,
  });

  final String id, gameId, name;
  final int minimumCents, rateBps, termRounds;
  final bool requiresApproval, active;

  Map<String, dynamic> toJson() => {
        'id': id,
        'gameId': gameId,
        'name': name,
        'minimumCents': minimumCents,
        'rateBps': rateBps,
        'termRounds': termRounds,
        'requiresApproval': requiresApproval,
        'active': active,
      };

  factory InvestmentProduct.fromJson(Map<String, dynamic> json) =>
      InvestmentProduct(
        id: json['id'] as String,
        gameId: json['gameId'] as String,
        name: json['name'] as String,
        minimumCents: json['minimumCents'] as int,
        rateBps: json['rateBps'] as int,
        termRounds: json['termRounds'] as int,
        requiresApproval: json['requiresApproval'] as bool? ?? true,
        active: json['active'] as bool? ?? true,
      );
}

class FinancialRequest {
  const FinancialRequest(
      {required this.id,
      required this.playerId,
      required this.type,
      required this.amountCents,
      required this.status,
      required this.createdAt,
      this.description});
  final String id;
  final String playerId;
  final String type;
  final int amountCents;
  final String status;
  final DateTime createdAt;
  final String? description;
}
