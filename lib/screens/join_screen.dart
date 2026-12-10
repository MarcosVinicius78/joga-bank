import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'game_screen.dart';
import '../services/local_server.dart';
import '../services/session_store.dart';

class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key, this.resumeSession});
  final SavedSession? resumeSession;

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  final _host = TextEditingController();
  final _port = TextEditingController(text: '4040');
  final _token = TextEditingController();
  bool _busy = false;
  bool _scanned = false;

  @override
  void initState() {
    super.initState();
    if (widget.resumeSession != null) {
      final session = widget.resumeSession!;
      _host.text = session.host;
      _port.text = '${session.port}';
      _token.text = session.token;
      WidgetsBinding.instance.addPostFrameCallback((_) => _join());
    }
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _token.dispose();
    super.dispose();
  }

  void _parse(String raw) {
    final parts = raw.split('|');
    if (parts.length == 4 && parts[0] == 'BID') {
      setState(() {
        _host.text = parts[1];
        _port.text = parts[2];
        _token.text = parts[3];
        _scanned = true;
      });
    }
  }

  Future<void> _join() async {
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim()) ?? 4040;
    final token = _token.text.trim();
    if (host.isEmpty || token.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Leia o QR Code ou informe IP e token.')),
      );
      return;
    }
    setState(() => _busy = true);
    final client = LocalClient();
    try {
      final completer = GameJoinCompleter();
      final pairing = Completer<void>();
      String? playerId = widget.resumeSession?.playerId;
      await client.connect(
        host: host,
        port: port,
        token: token,
        onState: (state) {
          if (!completer.isCompleted) completer.complete(state);
        },
        onError: (error) {
          if (!completer.isCompleted) completer.fail(error);
          if (!pairing.isCompleted) pairing.completeError(StateError(error));
        },
        deviceId: await SessionStore.deviceId(),
        onClaimed: (id) {
          playerId = id;
          if (!pairing.isCompleted) pairing.complete();
        },
        onOptions: (options) async {
          if (options.isEmpty || pairing.isCompleted) return;
          if (playerId != null) {
            client.claim(playerId!);
            return;
          }
          if (!mounted) return;
          final selected = await showDialog<String>(
            context: context,
            barrierDismissible: false,
            builder: (context) => AlertDialog(
              title: const Text('Escolha seu jogador'),
              content: const Text(
                  'O anfitrião precisará aprovar este celular antes de liberar operações.'),
              actions: options
                  .map((option) => TextButton(
                        onPressed: () =>
                            Navigator.pop(context, option['id'] as String),
                        child: Text(option['name'] as String),
                      ))
                  .toList(),
            ),
          );
          if (selected != null) {
            playerId = selected;
            client.claim(selected);
          }
        },
      );
      await pairing.future.timeout(const Duration(minutes: 5));
      final state = await completer.future.timeout(const Duration(seconds: 8));
      await SessionStore.save(SavedSession(
          gameId: state.gameId,
          host: host,
          port: port,
          token: token,
          isHost: false,
          playerId: playerId));
      if (!mounted) return;
      Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => GameScreen(
              args: GameScreenArguments(
                gameId: state.gameId,
                isHost: false,
                host: host,
                token: token,
                client: client,
                playerId: playerId,
              ),
            ),
          ));
    } catch (e) {
      await client.disconnect();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Falha ao entrar: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Entrar na partida')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SizedBox(
            height: 230,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: MobileScanner(
                onDetect: (capture) {
                  if (_scanned) return;
                  final value = capture.barcodes.isNotEmpty
                      ? capture.barcodes.first.rawValue
                      : null;
                  if (value != null) _parse(value);
                },
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text('Aponte a câmera para o QR Code exibido pelo anfitrião.'),
          const SizedBox(height: 22),
          TextField(
              controller: _host,
              decoration: const InputDecoration(labelText: 'IP do anfitrião')),
          const SizedBox(height: 12),
          TextField(
              controller: _port,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Porta')),
          const SizedBox(height: 12),
          TextField(
              controller: _token,
              decoration: const InputDecoration(labelText: 'Token da partida')),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy ? null : _join,
            child: _busy
                ? const CircularProgressIndicator()
                : const Text('Conectar à partida'),
          ),
        ],
      ),
    );
  }
}

class GameJoinCompleter {
  final _completer = Completer<dynamic>();
  bool get isCompleted => _completer.isCompleted;
  Future<dynamic> get future => _completer.future;
  void complete(dynamic state) => _completer.complete(state);
  void fail(String error) => _completer.completeError(StateError(error));
}
