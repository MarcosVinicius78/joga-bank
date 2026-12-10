import 'package:flutter_test/flutter_test.dart';
import 'package:banco_imobiliario_digital/models/financial_models.dart';

void main() {
  test('configurações financeiras preservam regras por partida', () {
    const original = FinancialSettings(
      gameId: 'game-1',
      loansEnabled: true,
      loanMinCents: 1000,
      loanMaxCents: 50000,
      loanInterestBps: 1250,
      loanMaxInstallments: 5,
      loanRequiresApproval: true,
      investmentsEnabled: true,
      investmentRateBps: 800,
      investmentMinDays: 2,
      investmentMaxDays: 30,
      rewardsEnabled: true,
      rewardAmountCents: 20000,
      rewardRoundsRequired: 1,
    );

    final restored = FinancialSettings.fromDb(original.toDb());
    expect(restored.gameId, original.gameId);
    expect(restored.loanMaxInstallments, 5);
    expect(restored.investmentRateBps, 800);
    expect(restored.rewardAmountCents, 20000);
  });
}
