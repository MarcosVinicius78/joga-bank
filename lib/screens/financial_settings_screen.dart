import 'package:flutter/material.dart';

import '../models/financial_models.dart';
import '../services/banking_service.dart';
import '../services/local_server.dart';
import 'investment_products_screen.dart';

class FinancialSettingsScreen extends StatefulWidget {
  const FinancialSettingsScreen(
      {super.key, required this.gameId, required this.server});
  final String gameId;
  final LocalServer server;

  @override
  State<FinancialSettingsScreen> createState() =>
      _FinancialSettingsScreenState();
}

class _FinancialSettingsScreenState extends State<FinancialSettingsScreen> {
  final _banking = BankingService();
  FinancialSettings? _settings;
  bool _loading = true;
  Map<String, TextEditingController> _fields = {};
  bool _loans = false, _investments = false, _rewards = false;
  bool _loanApproval = true,
      _investmentApproval = false,
      _rewardApproval = true;
  bool _investmentEarlyRedeem = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await _banking.getFinancialSettings(widget.gameId);
    _fields = {
      'reward': TextEditingController(
          text: (settings.rewardAmountCents / 100).toStringAsFixed(2)),
      'loanMin': TextEditingController(
          text: (settings.loanMinCents / 100).toStringAsFixed(2)),
      'loanMax': TextEditingController(
          text: (settings.loanMaxCents / 100).toStringAsFixed(2)),
      'loanRate': TextEditingController(
          text: (settings.loanInterestBps / 100).toStringAsFixed(2)),
      'installments':
          TextEditingController(text: '${settings.loanMaxInstallments}'),
      'autoDebitRounds':
          TextEditingController(text: '${settings.loanAutoDebitRounds}'),
      'investmentRate': TextEditingController(
          text: (settings.investmentRateBps / 100).toStringAsFixed(2)),
      'investmentMin':
          TextEditingController(text: '${settings.investmentMinDays}'),
      'investmentMax':
          TextEditingController(text: '${settings.investmentMaxDays}'),
      'investmentPenalty': TextEditingController(
          text: (settings.investmentEarlyPenaltyBps / 100).toStringAsFixed(2)),
      'rewardRounds':
          TextEditingController(text: '${settings.rewardRoundsRequired}'),
    };
    if (mounted)
      setState(() {
        _settings = settings;
        _loans = settings.loansEnabled;
        _investments = settings.investmentsEnabled;
        _rewards = settings.rewardsEnabled;
        _loanApproval = settings.loanRequiresApproval;
        _investmentApproval = settings.investmentRequiresApproval;
        _investmentEarlyRedeem = settings.investmentAllowEarlyRedeem;
        _rewardApproval = settings.rewardRequiresApproval;
        _loading = false;
      });
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  int _money(String key) =>
      ((double.tryParse(_fields[key]!.text.replaceAll(',', '.')) ?? 0) * 100)
          .round();
  int _integer(String key) => int.tryParse(_fields[key]!.text) ?? 1;

  Future<void> _save() async {
    final current = _settings!;
    final next = FinancialSettings(
      gameId: widget.gameId,
      loansEnabled: _loans,
      loanMinCents: _money('loanMin'),
      loanMaxCents: _money('loanMax'),
      loanInterestBps: _money('loanRate'),
      loanMaxInstallments: _integer('installments'),
      loanRequiresApproval: _loanApproval,
      loanAutoDebitRounds: _integer('autoDebitRounds'),
      loanAllowWhilePending: current.loanAllowWhilePending,
      loanAllowEarlyPayment: current.loanAllowEarlyPayment,
      loanPenaltyBps: current.loanPenaltyBps,
      investmentsEnabled: _investments,
      investmentRateBps: _money('investmentRate'),
      investmentMinDays: _integer('investmentMin'),
      investmentMaxDays: _integer('investmentMax'),
      investmentRequiresApproval: _investmentApproval,
      investmentAllowEarlyRedeem: _investmentEarlyRedeem,
      investmentEarlyPenaltyBps: _money('investmentPenalty'),
      rewardsEnabled: _rewards,
      rewardAmountCents: _money('reward'),
      rewardRoundsRequired: current.rewardRoundsRequired,
      rewardRequiresApproval: _rewardApproval,
      rewardAllowMultiplePending: current.rewardAllowMultiplePending,
    );
    await _banking.saveFinancialSettings(next);
    widget.server.broadcastSettings(next);
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Configurações salvas.')));
      Navigator.pop(context);
    }
  }

  Widget _field(String key, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: _fields[key],
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: label,
            filled: true,
            fillColor: Colors.white,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFFD5E0DC)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFFD5E0DC)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFF167C5A), width: 2),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_loading || _settings == null)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
        appBar:
            AppBar(title: const Text('Configurações financeiras'), actions: [
          IconButton(onPressed: _save, icon: const Icon(Icons.save_outlined))
        ]),
        body: ListView(padding: const EdgeInsets.all(18), children: [
          _section(Icons.credit_score_outlined, 'Empréstimos', _loans,
              (v) => setState(() => _loans = v)),
          if (_loans) ...[
            _field('loanMin', 'Valor mínimo'),
            _field('loanMax', 'Valor máximo'),
            _field('loanRate', 'Juros (%)'),
            _field('installments', 'Máximo de parcelas'),
            _field(
                'autoDebitRounds', 'Debitar após quantas rodadas (0 desativa)'),
            SwitchListTile(
                title: const Text('Exigir aprovação'),
                value: _loanApproval,
                onChanged: (v) => setState(() => _loanApproval = v))
          ],
          const SizedBox(height: 18),
          _section(Icons.savings_outlined, 'Investimentos', _investments,
              (v) => setState(() => _investments = v)),
          if (_investments) ...[
            OutlinedButton.icon(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => InvestmentProductsScreen(
                            gameId: widget.gameId, server: widget.server))),
                icon: const Icon(Icons.list_alt_outlined),
                label: const Text('Gerenciar opções de investimento')),
            const SizedBox(height: 12),
            _field('investmentRate', 'Rentabilidade anual (%)'),
            _field('investmentMin', 'Prazo mínimo em rodadas'),
            _field('investmentMax', 'Prazo máximo em rodadas'),
            SwitchListTile(
                title: const Text('Permitir resgate antecipado'),
                subtitle:
                    const Text('O resgate pode ter uma taxa configurável.'),
                value: _investmentEarlyRedeem,
                onChanged: (v) => setState(() => _investmentEarlyRedeem = v)),
            _field('investmentPenalty', 'Taxa de resgate antecipado (%)'),
            SwitchListTile(
                title: const Text('Exigir aprovação'),
                value: _investmentApproval,
                onChanged: (v) => setState(() => _investmentApproval = v))
          ],
          const SizedBox(height: 18),
          _section(Icons.emoji_events_outlined, 'Recompensas', _rewards,
              (v) => setState(() => _rewards = v)),
          if (_rewards) ...[
            _field('reward', 'Valor da recompensa'),
            SwitchListTile(
                title: const Text('Exigir aprovação'),
                value: _rewardApproval,
                onChanged: (v) => setState(() => _rewardApproval = v))
          ],
          const SizedBox(height: 24),
          FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save),
              label: const Text('Salvar configurações')),
        ]));
  }

  Widget _section(IconData icon, String title, bool value,
          ValueChanged<bool> onChanged) =>
      Card(
          color: Colors.white,
          elevation: 1,
          shadowColor: const Color(0x1A102A43),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: SwitchListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              secondary: CircleAvatar(
                  backgroundColor: const Color(0xFFE5F7EF),
                  foregroundColor: const Color(0xFF167C5A),
                  child: Icon(icon)),
              title: Text(title,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(value ? 'Ativo nesta partida' : 'Desativado'),
              value: value,
              activeThumbColor: const Color(0xFF167C5A),
              onChanged: onChanged));
}
