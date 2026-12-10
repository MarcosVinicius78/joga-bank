import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../models/financial_models.dart';
import '../services/banking_service.dart';
import '../services/local_server.dart';

class InvestmentProductsScreen extends StatefulWidget {
  const InvestmentProductsScreen(
      {super.key, required this.gameId, this.server});
  final String gameId;
  final LocalServer? server;
  @override
  State<InvestmentProductsScreen> createState() =>
      _InvestmentProductsScreenState();
}

class _InvestmentProductsScreenState extends State<InvestmentProductsScreen> {
  final _banking = BankingService();
  List<InvestmentProduct> _products = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final products = await _banking.investmentProducts(widget.gameId);
    if (mounted) setState(() => _products = products);
  }

  Future<void> _add() async {
    final name = TextEditingController();
    final minimum = TextEditingController(text: '5000');
    final rate = TextEditingController(text: '5');
    final rounds = TextEditingController(text: '1');
    var approval = true;
    final result = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
            builder: (context, setDialog) => AlertDialog(
                  title: const Text('Novo investimento'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                        controller: name,
                        decoration: const InputDecoration(
                            labelText: 'Nome do produto')),
                    const SizedBox(height: 14),
                    TextField(
                        controller: minimum,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Investimento mínimo (R\$)')),
                    const SizedBox(height: 14),
                    TextField(
                        controller: rate,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Rendimento por rodada (%)')),
                    const SizedBox(height: 14),
                    TextField(
                        controller: rounds,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Prazo em rodadas')),
                    SwitchListTile(
                        title: const Text('Exigir aprovação'),
                        value: approval,
                        onChanged: (value) =>
                            setDialog(() => approval = value)),
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Cancelar')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Salvar'))
                  ],
                )));
    if (result == true && name.text.trim().isNotEmpty) {
      await _banking.saveInvestmentProduct(InvestmentProduct(
          id: const Uuid().v4(),
          gameId: widget.gameId,
          name: name.text.trim(),
          minimumCents:
              ((double.tryParse(minimum.text.replaceAll(',', '.')) ?? 0) * 100)
                  .round(),
          rateBps:
              ((double.tryParse(rate.text.replaceAll(',', '.')) ?? 0) * 100)
                  .round(),
          termRounds: int.tryParse(rounds.text) ?? 1,
          requiresApproval: approval,
          active: true));
      await _load();
      await widget.server?.broadcastInvestmentProducts();
    }
    name.dispose();
    minimum.dispose();
    rate.dispose();
    rounds.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: const Text('Opções de investimento'),
          actions: [IconButton(onPressed: _add, icon: const Icon(Icons.add))]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (_products.isEmpty)
          const Card(
              child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(
                      'Cadastre produtos como CDB, poupança ou outros investimentos.'))),
        ..._products.map((product) => Card(
            child: ListTile(
                leading: const Icon(Icons.savings_outlined),
                title: Text(product.name),
                subtitle: Text(
                    'Mínimo: R\$ ${(product.minimumCents / 100).toStringAsFixed(2)} • ${product.rateBps / 100}% por rodada • ${product.termRounds} rodada(s)'),
                trailing: Icon(product.requiresApproval
                    ? Icons.verified_user_outlined
                    : Icons.flash_on_outlined)))),
      ]));
}
