import 'dart:math';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:uuid/uuid.dart';
import '../services/banking_service.dart';
import '../services/local_server.dart';
import 'game_screen.dart';
import '../services/session_store.dart';

class HostScreen extends StatefulWidget {
  const HostScreen({super.key, this.resume = false, this.resumeGameId});
  final bool resume;
  final String? resumeGameId;

  @override
  State<HostScreen> createState() => _HostScreenState();
}

class _HostScreenState extends State<HostScreen> {
  final _gameName = TextEditingController(text: 'Minha partida');
  final _players = [
    TextEditingController(text: 'Jogador 1'),
    TextEditingController(text: 'Jogador 2')
  ];
  final _balance = TextEditingController(text: '2500');
  final _currency = TextEditingController(text: 'R\$');
  bool _starting = false;
  String? _host;
  String? _token;
  String? _gameId;
  GameScreenArguments? _args;
  final _banking = BankingService();
  LocalServer? _server;

  @override
  void initState() {
    super.initState();
    if (widget.resume)
      WidgetsBinding.instance.addPostFrameCallback((_) => _resume());
  }

  @override
  void dispose() {
    _gameName.dispose();
    _balance.dispose();
    _currency.dispose();
    for (final p in _players) {
      p.dispose();
    }
    super.dispose();
  }

  Future<void> _create() async {
    final names =
        _players.map((e) => e.text.trim()).where((e) => e.isNotEmpty).toList();
    final initial =
        (double.tryParse(_balance.text.replaceAll(',', '.')) ?? 0) * 100;
    if (names.length < 2 || names.length > 8 || initial < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Informe de 2 a 8 jogadores e um saldo válido.')),
      );
      return;
    }
    setState(() => _starting = true);
    try {
      final uuid = const Uuid();
      _gameId = uuid.v4();
      _token = List.generate(
          24, (_) => Random.secure().nextInt(16).toRadixString(16)).join();
      final playerRecords = names
          .asMap()
          .entries
          .map((entry) => {
                'id': uuid.v4(),
                'name': entry.value,
                'colorValue': [
                  0xFF167C5A,
                  0xFF2864B4,
                  0xFFB35A24,
                  0xFF8A4AA8,
                  0xFFCA9B22,
                  0xFF247E8B,
                  0xFFB54C66,
                  0xFF59636D,
                ][entry.key],
              })
          .toList();
      await _banking.createGame(
        gameId: _gameId!,
        name: _gameName.text.trim().isEmpty
            ? 'Minha partida'
            : _gameName.text.trim(),
        currencySymbol:
            _currency.text.trim().isEmpty ? 'R\$' : _currency.text.trim(),
        initialBalanceCents: initial.round(),
        hostToken: _token!,
        players: playerRecords,
      );
      _server = LocalServer(bankingService: _banking);
      _host = await _server!.start(gameId: _gameId!, token: _token!);
      await SessionStore.save(SavedSession(
          gameId: _gameId!,
          host: _host!,
          port: 4040,
          token: _token!,
          isHost: true));
      _args = GameScreenArguments(
        gameId: _gameId!,
        isHost: true,
        host: _host!,
        token: _token!,
        server: _server,
        playerId: playerRecords.first['id'] as String,
      );
      setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Não foi possível iniciar: $e')));
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _resume() async {
    final saved = await SessionStore.load();
    if (widget.resumeGameId == null && (saved == null || !saved.isHost)) return;
    try {
      _gameId = widget.resumeGameId ?? saved!.gameId;
      _token = widget.resumeGameId == null
          ? saved!.token
          : await _banking.hostToken(_gameId!);
      _host = saved?.host ?? '127.0.0.1';
      _server = LocalServer(bankingService: _banking);
      _host = await _server!.start(gameId: _gameId!, token: _token!);
      final resumedState = await _banking.getState(_gameId!);
      final hostPlayer = resumedState.players
          .where((player) => !player.isEliminated)
          .firstOrNull;
      _args = GameScreenArguments(
          gameId: _gameId!,
          isHost: true,
          host: _host!,
          token: _token!,
          server: _server,
          initialState: resumedState,
          playerId: hostPlayer?.id);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Não foi possível retomar: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_args != null) {
      final payload = 'BID|$_host|4040|$_token';
      return Scaffold(
        appBar: AppBar(title: const Text('Aguardando jogadores')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Icon(Icons.wifi_tethering, size: 52),
              const SizedBox(height: 12),
              Text('Servidor ativo',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 6),
              // ignore: prefer_const_constructors
              Text('Conecte os outros celulares à mesma rede Wi-Fi.',
                  textAlign: TextAlign.center),
              const SizedBox(height: 20),
              Center(child: QrImageView(data: payload, size: 220)),
              SelectableText('Endereço: $_host:4040',
                  textAlign: TextAlign.center),
              const SizedBox(height: 8),
              const Text(
                  'No outro celular, escolha “Entrar em uma partida” e leia este QR Code.',
                  textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => GameScreen(args: _args!)),
                ),
                child: const Text('Abrir painel do banco'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Criar partida')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
              controller: _gameName,
              decoration: const InputDecoration(labelText: 'Nome da partida')),
          const SizedBox(height: 14),
          TextField(
              controller: _balance,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Saldo inicial por jogador', prefixText: 'R\$ ')),
          const SizedBox(height: 14),
          TextField(
              controller: _currency,
              decoration: const InputDecoration(labelText: 'Símbolo da moeda')),
          const SizedBox(height: 22),
          Text('Jogadores', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          ..._players.asMap().entries.map((entry) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  Expanded(
                      child: TextField(
                          controller: entry.value,
                          decoration: InputDecoration(
                              labelText: 'Jogador ${entry.key + 1}'))),
                  if (_players.length > 2)
                    IconButton(
                        onPressed: () => setState(() {
                              _players.removeAt(entry.key).dispose();
                            }),
                        icon: const Icon(Icons.remove_circle_outline)),
                ]),
              )),
          if (_players.length < 8)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _players.add(
                    TextEditingController(
                        text: 'Jogador ${_players.length + 1}'))),
                icon: const Icon(Icons.person_add),
                label: const Text('Adicionar jogador'),
              ),
            ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _starting ? null : _create,
            child: _starting
                ? const CircularProgressIndicator()
                : const Text('Criar partida e iniciar banco'),
          ),
        ],
      ),
    );
  }
}
