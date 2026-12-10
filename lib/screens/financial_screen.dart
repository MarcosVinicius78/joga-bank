import 'package:flutter/material.dart';
import '../models/financial_models.dart';
import '../models/game_state.dart';
import '../services/banking_service.dart';
import '../services/local_server.dart';
import 'financial_operation_screen.dart';

class FinancialScreen extends StatefulWidget {
  const FinancialScreen(
      {super.key,
      required this.gameId,
      required this.isHost,
      this.playerId,
      this.client,
      this.server,
      this.initialAction});
  final String gameId;
  final bool isHost;
  final String? playerId;
  final LocalClient? client;
  final LocalServer? server;
  final String? initialAction;

  @override
  State<FinancialScreen> createState() => _FinancialScreenState();
}

class _FinancialScreenState extends State<FinancialScreen> {
  final _banking = BankingService();
  GameState? _state;
  FinancialSettings? _settings;
  List<Map<String, Object?>> _loans = [];
  List<Map<String, Object?>> _investments = [];
  List<InvestmentProduct> _products = [];
  Map<String, int> _totals = const {
    'debtCents': 0,
    'investedCents': 0,
    'returnsCents': 0
  };
  String? _selectedPlayer;
  String _typeFilter = 'ALL';
  DateTime? _fromDate;
  DateTime? _toDate;
  bool _loading = true;

  String _money(int cents, String symbol) =>
      '$symbol ${(cents / 100).toStringAsFixed(2).replaceAll('.', ',')}';

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.initialAction != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        while (mounted && _loading) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        if (!mounted) return;
        if (widget.initialAction == 'loan') await _requestLoan();
        if (widget.initialAction == 'investment') await _requestInvestment();
        if (widget.initialAction == 'reward') await _requestReward();
        if (mounted && widget.initialAction != null) {
          Navigator.pop(context);
        }
      });
    }
  }

  Future<void> _load() async {
    final state = await _banking.getState(widget.gameId);
    final settings = widget.client?.latestSettings ??
        await _banking.getFinancialSettings(widget.gameId);
    final selected = widget.playerId ?? state.players.firstOrNull?.id;
    final totals = selected == null
        ? _totals
        : await _banking.financialTotals(
            gameId: widget.gameId, playerId: selected);
    final loans = selected == null
        ? <Map<String, Object?>>[]
        : await _banking.activeLoans(gameId: widget.gameId, playerId: selected);
    final investments = selected == null
        ? <Map<String, Object?>>[]
        : await _banking.activeInvestments(
            gameId: widget.gameId, playerId: selected);
    final products = widget.client?.latestInvestmentProducts ??
        await _banking.investmentProducts(widget.gameId);
    if (!mounted) return;
    setState(() {
      _state = state;
      _settings = settings;
      _selectedPlayer = selected;
      _totals = totals;
      _loans = loans;
      _investments = investments;
      _products = products;
      _loading = false;
    });
  }

  Future<void> _payLoan(Map<String, Object?> loan, String symbol) async {
    final remaining =
        (loan['total_due_cents'] as int) - (loan['paid_cents'] as int);
    final amount =
        TextEditingController(text: (remaining / 100).toStringAsFixed(2));
    await _formDialog('Pagar parcela', [
      TextField(
          controller: amount,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
              labelText: 'Valor restante ${_money(remaining, symbol)}'))
    ], () {
      final cents =
          ((double.tryParse(amount.text.replaceAll(',', '.')) ?? 0) * 100)
              .round();
      return _submit(
          'PAY_LOAN',
          {'loanId': loan['id'], 'amountCents': cents},
          () => _run(() => _banking.payLoan(
              loanId: loan['id'] as String,
              playerId: _selectedPlayer!,
              amountCents: cents)));
    });
    amount.dispose();
  }

  Future<void> _redeemInvestment(Map<String, Object?> investment) async {
    final available = investment['expected_cents'] as int;
    final maturityRound = investment['maturity_round'] as int? ?? 1;
    final maturity = DateTime.parse(investment['maturity_at'] as String);
    if ((_state?.currentRound ?? 1) < maturityRound &&
        !_settings!.investmentAllowEarlyRedeem) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'Disponível em ${maturity.day}/${maturity.month}/${maturity.year}.')));
      return;
    }
    final amount =
        TextEditingController(text: (available / 100).toStringAsFixed(2));
    final early = (_state?.currentRound ?? 1) < maturityRound;
    await _formDialog('Resgatar investimento', [
      Text(
          'Disponível: ${_money(available, _state!.currencySymbol)}${early ? ' • resgate antecipado' : ''}'),
      const SizedBox(height: 12),
      TextField(
        controller: amount,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
            labelText: 'Valor bruto para resgatar',
            helperText: 'Você pode resgatar uma parte ou todo o investimento.'),
      ),
    ], () {
      final cents =
          ((double.tryParse(amount.text.replaceAll(',', '.')) ?? 0) * 100)
              .round();
      return _submit(
          'REDEEM_INVESTMENT',
          {'investmentId': investment['id'], 'amountCents': cents},
          () => _run(() => _banking.redeemInvestment(
                investment['id'] as String,
                playerId: _selectedPlayer,
                amountCents: cents,
              )));
    });
    amount.dispose();
  }

  PlayerAccount? get _player =>
      _state?.players.where((p) => p.id == _selectedPlayer).firstOrNull;

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      await _load();
      if (widget.server != null) {
        widget.server!.broadcastState(await _banking.getState(widget.gameId));
        if (_settings != null) widget.server!.broadcastSettings(_settings!);
      }
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _submit(String type, Map<String, dynamic> payload,
      Future<void> Function() local) async {
    if (!widget.isHost && widget.client != null) {
      try {
        widget.client!.send(type, payload);
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Solicitação enviada ao banco.')));
      } catch (error) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(error.toString())));
      }
      return;
    }
    await local();
  }

  Future<void> _formDialog(
      String title, List<Widget> fields, Future<void> Function() submit) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => FinancialOperationScreen(
          title: title,
          fields: fields,
          onSubmit: submit,
        ),
      ),
    );
  }

  Future<void> _requestLoan() async {
    final amount = TextEditingController();
    final installments = TextEditingController(text: '1');
    await _formDialog('Solicitar empréstimo', [
      TextField(
          controller: amount,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Valor em reais')),
      TextField(
          controller: installments,
          keyboardType: TextInputType.number,
          decoration:
              const InputDecoration(labelText: 'Quantidade de parcelas')),
    ], () {
      final cents =
          ((double.tryParse(amount.text.replaceAll(',', '.')) ?? 0) * 100)
              .round();
      final count = int.tryParse(installments.text) ?? 1;
      return _submit(
          'REQUEST_LOAN',
          {'amountCents': cents, 'installments': count},
          () => _run(() => _banking
              .requestLoan(
                  gameId: widget.gameId,
                  playerId: _selectedPlayer!,
                  amountCents: cents,
                  installments: count)
              .then((_) {})));
    });
    amount.dispose();
    installments.dispose();
  }

  Future<void> _requestInvestment() async {
    final amount = TextEditingController();
    final days = TextEditingController(
        text:
            '${_products.firstOrNull?.termRounds ?? _settings!.investmentMinDays}');
    InvestmentProduct? selectedProduct = _products.firstOrNull;
    final fields = <Widget>[];
    if (_products.isNotEmpty) {
      fields.add(DropdownButtonFormField<InvestmentProduct>(
          initialValue: selectedProduct,
          decoration: const InputDecoration(labelText: 'Produto'),
          items: _products
              .map((product) => DropdownMenuItem(
                  value: product,
                  child: Text(
                      '${product.name} • mínimo ${_money(product.minimumCents, _state!.currencySymbol)}')))
              .toList(),
          onChanged: (value) => selectedProduct = value));
    }
    fields.add(TextField(
        controller: amount,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Valor em reais')));
    if (_products.isEmpty) {
      fields.add(TextField(
          controller: days,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Prazo em rodadas')));
    }
    await _formDialog('Aplicar investimento', [
      ...fields,
    ], () {
      final cents =
          ((double.tryParse(amount.text.replaceAll(',', '.')) ?? 0) * 100)
              .round();
      final term = selectedProduct?.termRounds ?? int.tryParse(days.text) ?? 1;
      return _submit(
          'REQUEST_INVESTMENT',
          {
            'amountCents': cents,
            'days': term,
            'productId': selectedProduct?.id
          },
          () => _run(() => _banking
              .requestInvestment(
                  gameId: widget.gameId,
                  playerId: _selectedPlayer!,
                  amountCents: cents,
                  days: term,
                  productId: selectedProduct?.id)
              .then((_) {})));
    });
    amount.dispose();
    days.dispose();
  }

  Future<void> _requestReward() async {
    await _formDialog('Solicitar recompensa por volta', [
      const Text(
          'Solicite quando completar uma volta no tabuleiro físico. O anfitrião irá analisar e aprovar ou rejeitar a solicitação.')
    ], () {
      return _submit(
          'REQUEST_REWARD',
          const {},
          () => _run(() => _banking
              .requestRoundReward(
                  gameId: widget.gameId, playerId: _selectedPlayer!)
              .then((_) {})));
    });
  }

  // ignore: unused_element
  Future<void> _settingsDialog() async {
    var loans = _settings!.loansEnabled;
    var investments = _settings!.investmentsEnabled;
    var rewards = _settings!.rewardsEnabled;
    var loanApproval = _settings!.loanRequiresApproval;
    var investmentApproval = _settings!.investmentRequiresApproval;
    var rewardApproval = _settings!.rewardRequiresApproval;
    final reward = TextEditingController(
        text: (_settings!.rewardAmountCents / 100).toStringAsFixed(2));
    final loanMin = TextEditingController(
        text: (_settings!.loanMinCents / 100).toStringAsFixed(2));
    final loanMax = TextEditingController(
        text: (_settings!.loanMaxCents / 100).toStringAsFixed(2));
    final loanRate = TextEditingController(
        text: (_settings!.loanInterestBps / 100).toStringAsFixed(2));
    final loanInstallments =
        TextEditingController(text: '${_settings!.loanMaxInstallments}');
    final investmentRate = TextEditingController(
        text: (_settings!.investmentRateBps / 100).toStringAsFixed(2));
    final investmentMinDays =
        TextEditingController(text: '${_settings!.investmentMinDays}');
    final investmentMaxDays =
        TextEditingController(text: '${_settings!.investmentMaxDays}');
    final rewardRounds =
        TextEditingController(text: '${_settings!.rewardRoundsRequired}');
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('Configurações financeiras'),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            SwitchListTile(
                title: const Text('Empréstimos'),
                value: loans,
                onChanged: (value) => setDialog(() => loans = value)),
            SwitchListTile(
                title: const Text('Investimentos'),
                value: investments,
                onChanged: (value) => setDialog(() => investments = value)),
            SwitchListTile(
                title: const Text('Recompensa por volta'),
                value: rewards,
                onChanged: (value) => setDialog(() => rewards = value)),
            TextField(
                controller: reward,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Valor da recompensa')),
            TextField(
                controller: loanMin,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Empréstimo mínimo')),
            TextField(
                controller: loanMax,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Empréstimo máximo')),
            TextField(
                controller: loanRate,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Juros do empréstimo (%)')),
            TextField(
                controller: loanInstallments,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Máximo de parcelas')),
            SwitchListTile(
                title: const Text('Aprovar empréstimos'),
                value: loanApproval,
                onChanged: (value) => setDialog(() => loanApproval = value)),
            TextField(
                controller: investmentRate,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Rentabilidade anual (%)')),
            TextField(
                controller: investmentMinDays,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Prazo mínimo do investimento (dias)')),
            TextField(
                controller: investmentMaxDays,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Prazo máximo do investimento (dias)')),
            SwitchListTile(
                title: const Text('Aprovar investimentos'),
                value: investmentApproval,
                onChanged: (value) =>
                    setDialog(() => investmentApproval = value)),
            TextField(
                controller: rewardRounds,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Voltas necessárias')),
            SwitchListTile(
                title: const Text('Aprovar recompensas'),
                value: rewardApproval,
                onChanged: (value) => setDialog(() => rewardApproval = value)),
          ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  final next = FinancialSettings(
                    gameId: widget.gameId,
                    loansEnabled: loans,
                    loanMinCents:
                        ((double.tryParse(loanMin.text.replaceAll(',', '.')) ??
                                    0) *
                                100)
                            .round(),
                    loanMaxCents:
                        ((double.tryParse(loanMax.text.replaceAll(',', '.')) ??
                                    0) *
                                100)
                            .round(),
                    loanInterestBps:
                        ((double.tryParse(loanRate.text.replaceAll(',', '.')) ??
                                    0) *
                                100)
                            .round(),
                    loanMaxInstallments:
                        int.tryParse(loanInstallments.text) ?? 1,
                    loanRequiresApproval: loanApproval,
                    loanAllowWhilePending: _settings!.loanAllowWhilePending,
                    loanAllowEarlyPayment: _settings!.loanAllowEarlyPayment,
                    loanPenaltyBps: _settings!.loanPenaltyBps,
                    investmentsEnabled: investments,
                    investmentRateBps: ((double.tryParse(
                                    investmentRate.text.replaceAll(',', '.')) ??
                                0) *
                            100)
                        .round(),
                    investmentMinDays:
                        int.tryParse(investmentMinDays.text) ?? 1,
                    investmentMaxDays:
                        int.tryParse(investmentMaxDays.text) ?? 1,
                    investmentRequiresApproval: investmentApproval,
                    investmentAllowEarlyRedeem:
                        _settings!.investmentAllowEarlyRedeem,
                    investmentEarlyPenaltyBps:
                        _settings!.investmentEarlyPenaltyBps,
                    rewardsEnabled: rewards,
                    rewardAmountCents:
                        ((double.tryParse(reward.text.replaceAll(',', '.')) ??
                                    0) *
                                100)
                            .round(),
                    rewardRoundsRequired: int.tryParse(rewardRounds.text) ?? 1,
                    rewardRequiresApproval: rewardApproval,
                    rewardAllowMultiplePending:
                        _settings!.rewardAllowMultiplePending,
                  );
                  _run(() => _banking.saveFinancialSettings(next));
                },
                child: const Text('Salvar')),
          ],
        ),
      ),
    );
    reward.dispose();
    loanMin.dispose();
    loanMax.dispose();
    loanRate.dispose();
    loanInstallments.dispose();
    investmentRate.dispose();
    investmentMinDays.dispose();
    investmentMaxDays.dispose();
    rewardRounds.dispose();
  }

  void _receipt(LedgerEntry entry, String symbol) {
    showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
                title: const Text('Comprovante visual'),
                content: Text(
                    'ID: ${entry.id}\n${entry.description}\nValor: ${_money(entry.amountCents, symbol)}\nSaldo anterior: ${entry.balanceBeforeCents == null ? '-' : _money(entry.balanceBeforeCents!, symbol)}\nSaldo posterior: ${entry.balanceAfterCents == null ? '-' : _money(entry.balanceAfterCents!, symbol)}\nData: ${entry.createdAt}'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Fechar'))
                ]));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _state == null || _settings == null)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final state = _state!;
    final player = _player;
    final entries = state.history.where((entry) {
      final date = entry.createdAt;
      return (entry.fromPlayerName == player?.name ||
              entry.toPlayerName == player?.name) &&
          (_typeFilter == 'ALL' || entry.type == _typeFilter) &&
          (_fromDate == null || !date.isBefore(_fromDate!)) &&
          (_toDate == null ||
              !date.isAfter(_toDate!.add(const Duration(days: 1))));
    });
    return Scaffold(
      appBar: AppBar(title: const Text('Central financeira')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (player != null)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Saldo disponível',
                              style: Theme.of(context).textTheme.labelLarge),
                          Text(
                              _money(player.balanceCents, state.currencySymbol),
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineMedium
                                  ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary)),
                          const SizedBox(height: 12),
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            Chip(
                                label: Text(
                                    'Dívidas ${_money(_totals['debtCents']!, state.currencySymbol)}')),
                            Chip(
                                label: Text(
                                    'Investido ${_money(_totals['investedCents']!, state.currencySymbol)}')),
                            Chip(
                                label: Text(
                                    'Rendimentos ${_money(_totals['returnsCents']!, state.currencySymbol)}'))
                          ]),
                          const SizedBox(height: 14),
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            if (_settings!.loansEnabled)
                              FilledButton.tonalIcon(
                                  onPressed: _requestLoan,
                                  icon: const Icon(Icons.request_quote),
                                  label: const Text('Empréstimo')),
                            if (_settings!.investmentsEnabled)
                              FilledButton.tonalIcon(
                                  onPressed: _requestInvestment,
                                  icon: const Icon(Icons.savings_outlined),
                                  label: const Text('Investir')),
                            if (_settings!.rewardsEnabled)
                              OutlinedButton.icon(
                                  onPressed: _requestReward,
                                  icon: const Icon(Icons.flag_outlined),
                                  label: const Text('Recompensa'))
                          ]),
                        ]))),
          if (_loans.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(children: [
              Icon(Icons.credit_score_outlined,
                  color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Text('Crédito e empréstimos',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700)),
            ]),
            Text('Empréstimos ativos',
                style: Theme.of(context).textTheme.titleMedium),
            ..._loans.map(
              (loan) => Card(
                  child: ListTile(
                      title: Text(
                          'Devido ${_money((loan['total_due_cents'] as int) - (loan['paid_cents'] as int), state.currencySymbol)}'),
                      subtitle: Text(
                          '${loan['installments']} parcelas • pago ${_money(loan['paid_cents'] as int, state.currencySymbol)}'),
                      trailing: TextButton(
                          onPressed: () => _payLoan(loan, state.currencySymbol),
                          child: const Text('Pagar')))),
            ),
          ],
          if (_investments.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(children: [
              Icon(Icons.savings_outlined,
                  color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Text('Carteira de investimentos',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700)),
            ]),
            Text('Investimentos ativos',
                style: Theme.of(context).textTheme.titleMedium),
            ..._investments.map(
              (investment) => Card(
                  child: ListTile(
                      title: Text(_money(investment['expected_cents'] as int,
                          state.currencySymbol)),
                      subtitle: Text(
                          'Vencimento na rodada ${investment['maturity_round'] ?? '-'}'),
                      trailing: TextButton(
                          onPressed: () => _redeemInvestment(investment),
                          child: const Text('Resgatar')))),
            ),
          ],
          const SizedBox(height: 16),
          Text('Meu extrato', style: Theme.of(context).textTheme.titleLarge),
          DropdownButtonFormField<String>(
              initialValue: _typeFilter,
              decoration: const InputDecoration(labelText: 'Filtrar por tipo'),
              items: const [
                DropdownMenuItem(
                    value: 'ALL', child: Text('Todas as movimentações')),
                DropdownMenuItem(
                    value: 'TRANSFER', child: Text('Transferências')),
                DropdownMenuItem(
                    value: 'BANK_CREDIT', child: Text('Recebimentos do banco')),
                DropdownMenuItem(
                    value: 'BANK_PAYMENT', child: Text('Pagamentos ao banco'))
              ],
              onChanged: (value) =>
                  setState(() => _typeFilter = value ?? 'ALL')),
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(
                onPressed: () async {
                  final value = await showDatePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                      initialDate: _fromDate ?? DateTime.now());
                  if (value != null) setState(() => _fromDate = value);
                },
                icon: const Icon(Icons.calendar_today),
                label: Text(_fromDate == null
                    ? 'Data inicial'
                    : '${_fromDate!.day}/${_fromDate!.month}')),
            OutlinedButton.icon(
                onPressed: () async {
                  final value = await showDatePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                      initialDate: _toDate ?? DateTime.now());
                  if (value != null) setState(() => _toDate = value);
                },
                icon: const Icon(Icons.event),
                label: Text(_toDate == null
                    ? 'Data final'
                    : '${_toDate!.day}/${_toDate!.month}')),
            if (_fromDate != null || _toDate != null)
              IconButton(
                  onPressed: () => setState(() {
                        _fromDate = null;
                        _toDate = null;
                      }),
                  icon: const Icon(Icons.clear),
                  tooltip: 'Limpar período')
          ]),
          ...entries.map((entry) => ListTile(
              onTap: () => _receipt(entry, state.currencySymbol),
              leading: CircleAvatar(
                  child: Icon(entry.type == 'TRANSFER'
                      ? Icons.swap_horiz
                      : Icons.account_balance)),
              title: Text(entry.description),
              subtitle: Text(
                  '${entry.fromPlayerName ?? 'Banco'} → ${entry.toPlayerName ?? 'Banco'}'),
              trailing: Text(_money(entry.amountCents, state.currencySymbol)))),
        ]),
      ),
    );
  }
}
