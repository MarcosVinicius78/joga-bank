import 'package:flutter/material.dart';

import '../models/rule_package_models.dart';
import '../models/tax_models.dart';
import '../services/rule_package_service.dart';
import '../services/tax_service.dart';

class RulePackagesScreen extends StatefulWidget {
  const RulePackagesScreen({super.key, this.gameId});
  final String? gameId;
  @override
  State<RulePackagesScreen> createState() => _RulePackagesScreenState();
}

class _RulePackagesScreenState extends State<RulePackagesScreen> {
  final _service = RulePackageService();
  final _taxService = TaxService();
  List<RulePackage> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await _service.list();
    if (mounted) setState(() => _items = items);
  }

  Future<void> _create() async {
    final name = TextEditingController();
    final description = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Novo pacote de regras'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(
                      controller: name,
                      decoration: const InputDecoration(labelText: 'Nome')),
                  const SizedBox(height: 14),
                  TextField(
                      controller: description,
                      decoration:
                          const InputDecoration(labelText: 'Descrição')),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancelar')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Criar'))
                ]));
    if (ok == true && name.text.trim().isNotEmpty) {
      final taxes = widget.gameId == null
          ? const <TaxConfiguration>[]
          : await _taxService.listTaxes(widget.gameId!);
      await _service.create(
          name: name.text, description: description.text, taxes: taxes);
    }
    name.dispose();
    description.dispose();
    await _load();
  }

  Future<void> _show(RulePackage package) async {
    await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
                title: Text(package.name),
                content: SingleChildScrollView(
                    child: Text(
                        'Versão ${package.version}\n${package.description}\n\nImpostos: ${package.taxes.length}\n\n${package.encode()}')),
                actions: [
                  if (widget.gameId != null)
                    FilledButton(
                        onPressed: () async {
                          await _service.applyToGame(
                              package: package, gameId: widget.gameId!);
                          if (context.mounted) Navigator.pop(context);
                        },
                        child: const Text('Aplicar nesta partida')),
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Fechar'))
                ]));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Pacotes de regras'), actions: [
          IconButton(onPressed: _create, icon: const Icon(Icons.add))
        ]),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_items.isEmpty)
                const Card(
                    child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('Nenhum pacote salvo.'))),
              ..._items.where((p) => p.active).map((p) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.inventory_2_outlined),
                      title: Text(p.name),
                      subtitle:
                          Text('v${p.version} • ${p.taxes.length} impostos'),
                      onTap: () => _show(p),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) async {
                          if (v == 'duplicate') await _service.duplicate(p);
                          if (v == 'favorite') {
                            await _service.setFavorite(p.id, !p.favorite);
                          }
                          if (v == 'delete') await _service.delete(p.id);
                          await _load();
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                              value: 'duplicate', child: Text('Duplicar')),
                          PopupMenuItem(
                              value: 'favorite',
                              child: Text(p.favorite
                                  ? 'Remover favorito'
                                  : 'Favoritar')),
                          const PopupMenuItem(
                              value: 'delete', child: Text('Excluir'))
                        ],
                      ),
                    ),
                  )),
            ],
          ),
        ),
      );
}
