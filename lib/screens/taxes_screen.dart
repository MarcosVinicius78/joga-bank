import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../models/game_state.dart';
import '../models/tax_models.dart';
import '../services/banking_service.dart';
import '../services/local_server.dart';
import '../services/tax_service.dart';

class TaxesScreen extends StatefulWidget {
  const TaxesScreen(
      {super.key,
      required this.gameId,
      required this.isHost,
      this.playerId,
      this.server,
      this.client});
  final String gameId;
  final bool isHost;
  final String? playerId;
  final LocalServer? server;
  final LocalClient? client;

  @override
  State<TaxesScreen> createState() => _TaxesScreenState();
}

class _TaxesScreenState extends State<TaxesScreen> {
  final _taxes = TaxService();
  final _banking = BankingService();
  List<TaxConfiguration> _items = [];
  List<TaxAssessment> _assessments = [];
  GameState? _state;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final state = await _banking.getState(widget.gameId);
      final sourceItems = widget.isHost || widget.client == null
          ? await _taxes.listTaxes(widget.gameId)
          : widget.client!.latestTaxes;
      final items = sourceItems
          .where((tax) =>
              tax.frequency == TaxFrequency.financialOperation ||
              tax.frequency == TaxFrequency.everyRound ||
              tax.frequency == TaxFrequency.everyNRounds)
          .toList();
      final assessments = widget.isHost || widget.client == null
          ? await _taxes.listAssessments(widget.gameId,
              playerId: widget.isHost ? null : widget.playerId)
          : widget.client!.latestTaxAssessments
              .where((item) => item.playerId == widget.playerId)
              .toList();
      if (mounted)
        setState(() {
          _state = state;
          _items = items;
          _assessments = assessments;
          _loading = false;
        });
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _newTax() async {
    final name = TextEditingController();
    final value = TextEditingController(text: '1000');
    final rate = TextEditingController(text: '10');
    final interval = TextEditingController(text: '1');
    final threshold = TextEditingController(text: '0');
    var type = TaxCalculationType.fixed;
    var frequency = TaxFrequency.everyNRounds;
    var approval = true;
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
                  title: const Text('Novo imposto'),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                        controller: name,
                        decoration: const InputDecoration(labelText: 'Nome')),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<TaxCalculationType>(
                        initialValue: type,
                        decoration: const InputDecoration(labelText: 'Tipo'),
                        items: const [
                          DropdownMenuItem(
                              value: TaxCalculationType.fixed,
                              child: Text('Valor fixo')),
                          DropdownMenuItem(
                              value: TaxCalculationType.balancePercent,
                              child: Text('% do saldo')),
                          DropdownMenuItem(
                              value: TaxCalculationType.transactionPercent,
                              child: Text('% da transferência')),
                        ],
                        onChanged: (v) =>
                            setDialogState(() => type = v ?? type)),
                    if (type == TaxCalculationType.balancePercent) ...[
                      const SizedBox(height: 14),
                      TextField(
                          controller: threshold,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'Saldo mínimo para cobrar (R\$)',
                              helperText:
                                  'Ex.: 5000,00 = cobrar acima de R\$ 5.000,00')),
                    ],
                    const SizedBox(height: 14),
                    DropdownButtonFormField<TaxFrequency>(
                        initialValue: frequency,
                        decoration: const InputDecoration(
                            labelText: 'Momento da cobrança'),
                        items: const [
                          DropdownMenuItem(
                              value: TaxFrequency.everyNRounds,
                              child: Text('A cada quantidade de rodadas')),
                          DropdownMenuItem(
                              value: TaxFrequency.financialOperation,
                              child: Text('Em cada transferência')),
                        ],
                        onChanged: (v) =>
                            setDialogState(() => frequency = v ?? frequency)),
                    const SizedBox(height: 14),
                    if (frequency == TaxFrequency.everyNRounds)
                      TextField(
                          controller: interval,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'Cobrar a cada quantas rodadas?')),
                    if (frequency == TaxFrequency.everyNRounds)
                      const SizedBox(height: 14),
                    TextField(
                        controller: value,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Valor em centavos')),
                    if (type == TaxCalculationType.balancePercent ||
                        type == TaxCalculationType.wealthPercent ||
                        type == TaxCalculationType.transactionPercent) ...[
                      const SizedBox(height: 14),
                      TextField(
                          controller: rate,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'Percentual')),
                    ],
                    const SizedBox(height: 8),
                    SwitchListTile(
                        title: const Text('Exigir aprovação do anfitrião'),
                        value: approval,
                        onChanged: (v) => setDialogState(() => approval = v)),
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Cancelar')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Salvar'))
                  ],
                )));
    if (ok != true || name.text.trim().isEmpty) {
      name.dispose();
      value.dispose();
      rate.dispose();
      interval.dispose();
      threshold.dispose();
      return;
    }
    final now = DateTime.now();
    final configuredInterval = int.tryParse(interval.text) ?? 1;
    final tax = TaxConfiguration(
        id: const Uuid().v4(),
        gameId: widget.gameId,
        name: name.text.trim(),
        description: '',
        identifier: name.text.trim().toLowerCase().replaceAll(' ', '_'),
        category: 'personalizado',
        calculationType: type,
        base: frequency == TaxFrequency.financialOperation
            ? 'transaction'
            : type == TaxCalculationType.wealthPercent
                ? 'wealth'
                : type == TaxCalculationType.transactionPercent
                    ? 'transaction'
                    : 'balance',
        frequency: frequency,
        active: true,
        requiresApproval: approval,
        amountCents: int.tryParse(value.text) ?? 0,
        rateBps: ((double.tryParse(rate.text.replaceAll(',', '.')) ?? 0) * 100)
            .round(),
        amountPerPropertyCents: 0,
        propertyThreshold: 0,
        balanceThresholdCents: type == TaxCalculationType.balancePercent
            ? ((double.tryParse(threshold.text.replaceAll(',', '.')) ?? 0) *
                    100)
                .round()
            : 0,
        minCents: null,
        maxCents: null,
        interval: frequency == TaxFrequency.everyNRounds
            ? (configuredInterval < 1 ? 1 : configuredInterval)
            : null,
        startRound: null,
        endRound: null,
        targetPlayerIds: const [],
        exemptPlayerIds: const [],
        brackets: const [],
        createdAt: now,
        updatedAt: now);
    await _taxes.saveTax(tax);
    await widget.server?.broadcastTaxes();
    name.dispose();
    value.dispose();
    rate.dispose();
    interval.dispose();
    threshold.dispose();
    await _load();
  }

  // ignore: unused_element
  Future<void> _charge(TaxConfiguration tax) async {
    if (_state == null) return;
    final trigger = 'manual-${DateTime.now().microsecondsSinceEpoch}';
    var paid = 0;
    var pending = 0;
    var failed = 0;
    for (final player in _state!.players.where((p) => !p.isEliminated)) {
      try {
        final assessment = await _taxes.assess(
            tax: tax,
            playerId: player.id,
            balanceCents: player.balanceCents,
            triggerKey: trigger);
        if (assessment.status == 'paid') {
          paid++;
          widget.server?.broadcastState(await _banking.getState(widget.gameId));
        }
        if (assessment.status == 'pending') pending++;
      } catch (_) {
        failed++;
      }
    }
    await widget.server?.broadcastTaxes();
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Cobrança processada: $paid debitada(s), '
              '$pending pendente(s) de aprovação, $failed falha(s).')));
    }
  }

  Future<void> _decide(TaxAssessment item, bool approve) async {
    try {
      if (approve) {
        await _taxes.approve(item.id);
        widget.server?.broadcastState(await _banking.getState(widget.gameId));
      } else {
        await _taxes.reject(item.id);
      }
      await widget.server?.broadcastTaxes();
      await _load();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  static String _label(Enum value) => switch (value.name) {
        'fixed' => 'Valor fixo',
        'balancePercent' => '% do saldo',
        'wealthPercent' => '% do patrimônio',
        'perProperty' => 'Por propriedade',
        'propertyCount' => 'Por quantidade de propriedades',
        'transactionPercent' => '% da movimentação',
        'progressive' => 'Faixas progressivas',
        _ => value.name,
      };

  @override
  Widget build(BuildContext context) {
    if (_loading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
        appBar: AppBar(title: const Text('Impostos e tributos'), actions: [
          if (widget.isHost)
            IconButton(onPressed: _newTax, icon: const Icon(Icons.add))
        ]),
        body: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              if (_items.isEmpty)
                const Card(
                    child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('Nenhum imposto cadastrado.'))),
              ..._items.map((tax) => Card(
                  child: ListTile(
                      leading: Icon(tax.active
                          ? Icons.receipt_long
                          : Icons.pause_circle_outline),
                      title: Text(tax.name),
                      subtitle: Text(
                          '${_label(tax.calculationType)} • ${tax.requiresApproval ? 'aprovação' : 'automático'}${tax.interval != null ? ' • a cada ${tax.interval} rodada(s)' : ''}${tax.balanceThresholdCents > 0 ? ' • acima de R\$ ${(tax.balanceThresholdCents / 100).toStringAsFixed(2)}' : ''}'),
                      trailing: widget.isHost
                          ? PopupMenuButton<String>(
                              onSelected: (v) async {
                                if (v == 'toggle') {
                                  await _taxes.setActive(tax.id, !tax.active);
                                  await widget.server?.broadcastTaxes();
                                  await _load();
                                }
                              },
                              itemBuilder: (_) => [
                                    const PopupMenuItem(
                                        child: Text('Gerar cobrança')),
                                    PopupMenuItem(
                                        value: 'toggle',
                                        child: Text(tax.active
                                            ? 'Desativar'
                                            : 'Ativar'))
                                  ])
                          : null))),
              if (widget.isHost &&
                  _assessments.any((a) => a.status == 'pending')) ...[
                const Padding(
                    padding: EdgeInsets.only(top: 20, bottom: 8),
                    child: Text('Cobranças pendentes',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold))),
                ..._assessments
                    .where((a) => a.status == 'pending')
                    .map((a) => Card(
                        child: ListTile(
                            title: Text('Valor: ${a.calculatedCents} centavos'),
                            subtitle: Text(a.calculationMemory),
                            trailing: Wrap(children: [
                              IconButton(
                                  onPressed: () => _decide(a, true),
                                  icon: const Icon(Icons.check,
                                      color: Colors.green)),
                              IconButton(
                                  onPressed: () => _decide(a, false),
                                  icon: const Icon(Icons.close,
                                      color: Colors.red))
                            ])))),
              ],
              const Padding(
                  padding: EdgeInsets.only(top: 20, bottom: 8),
                  child: Text('Histórico de cobranças',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold))),
              ..._assessments.map((a) => ListTile(
                  title: Text('${a.calculatedCents} centavos'),
                  subtitle: Text('${a.status} • ${a.calculationMemory}'))),
            ])));
  }
}
