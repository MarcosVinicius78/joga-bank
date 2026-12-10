import 'dart:async';

import 'package:flutter/material.dart';

import '../models/game_state.dart';
import '../models/round_models.dart';
import '../services/banking_service.dart';
import '../services/local_server.dart';
import '../services/round_service.dart';
import '../services/tax_service.dart';

class RoundScreen extends StatefulWidget {
  const RoundScreen(
      {super.key,
      required this.gameId,
      required this.isHost,
      this.server,
      this.client,
      this.playerId,
      this.initialState});
  final String gameId;
  final bool isHost;
  final LocalServer? server;
  final LocalClient? client;
  final String? playerId;
  final GameState? initialState;
  @override
  State<RoundScreen> createState() => _RoundScreenState();
}

class _RoundScreenState extends State<RoundScreen> {
  final _rounds = RoundService();
  final _banking = BankingService();
  final _taxes = TaxService();
  RoundSnapshot? _round;
  GameState? _state;
  bool _loading = true;
  StreamSubscription<RoundSnapshot>? _roundSubscription;

  @override
  void initState() {
    super.initState();
    if (widget.isHost) {
      _roundSubscription = widget.server?.rounds.listen((round) {
        if (mounted) setState(() => _round = round);
      });
    }
    _load();
  }

  @override
  void dispose() {
    _roundSubscription?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final state =
          widget.initialState ?? await _banking.getState(widget.gameId);
      final round = widget.isHost || widget.client == null
          ? await _rounds.current(widget.gameId)
          : widget.client!.latestRound;
      if (mounted)
        setState(() {
          _state = state;
          _round = round;
          _loading = false;
        });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _set(PlayerAccount player, PlayerRoundState status) async {
    if (!widget.isHost) return;
    try {
      String? reason;
      if (status == PlayerRoundState.skipped) {
        reason = await _reason();
        if (reason == null) return;
      }
      await _rounds.setPlayerStatus(
          gameId: widget.gameId,
          playerId: player.id,
          status: status,
          reason: reason);
      await widget.server?.broadcastRound();
      await _load();
    } catch (e) {
      _error(e);
    }
  }

  Future<String?> _reason() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Dispensar jogada'),
              content: TextField(
                  controller: controller,
                  autofocus: true,
                  decoration:
                      const InputDecoration(labelText: 'Justificativa')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancelar')),
                FilledButton(
                    onPressed: () =>
                        Navigator.pop(context, controller.text.trim()),
                    child: const Text('Confirmar'))
              ],
            ));
    controller.dispose();
    return result == null || result.isEmpty ? null : result;
  }

  Future<void> _finish() async {
    if (!widget.isHost || _round == null || !_round!.canFinish) return;
    final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Finalizar rodada'),
              content: Text(
                  'Encerrar a rodada ${_round!.roundNumber} e iniciar a próxima?'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancelar')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Finalizar'))
              ],
            ));
    if (confirm != true) return;
    try {
      final completedRound = _round!.roundNumber;
      final playersBeforeFinish = _state!.players;
      await _rounds.finish(widget.gameId);
      await _taxes.applyRoundTaxes(
          gameId: widget.gameId,
          roundNumber: completedRound,
          players: playersBeforeFinish);
      final loanWarnings =
          await _banking.processLoanRound(widget.gameId, completedRound);
      final state = await _banking.getState(widget.gameId);
      widget.server?.broadcastState(state);
      await widget.server?.broadcastRound();
      await widget.server?.broadcastTaxes();
      if (loanWarnings.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            duration: const Duration(seconds: 8),
            content: Text(loanWarnings.join('\n'))));
      }
      await _load();
    } catch (e) {
      _error(e);
    }
  }

  void _completeMyTurn() {
    try {
      widget.client?.send('COMPLETE_TURN', {});
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Jogada marcada como concluída.')));
    } catch (e) {
      _error(e);
    }
  }

  void _error(Object error) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(error.toString())));

  @override
  Widget build(BuildContext context) {
    if (_loading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final round = _round;
    final state = _state;
    if (round == null || state == null)
      return const Scaffold(
          body: Center(child: Text('Aguardando sincronização da rodada.')));
    final active = state.players.where((p) => !p.isEliminated).toList();
    final byPlayer = {for (final item in round.statuses) item.playerId: item};
    final completed = active
        .where((p) => byPlayer[p.id]?.status != PlayerRoundState.pending)
        .length;
    final pendingNames = active
        .where((p) => byPlayer[p.id]?.status == PlayerRoundState.pending)
        .map((p) => p.name)
        .join(', ');
    return Scaffold(
        appBar: AppBar(title: Text('Rodada ${round.roundNumber}')),
        body: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Rodada geral ${round.roundNumber}',
                                style:
                                    Theme.of(context).textTheme.headlineSmall),
                            const SizedBox(height: 8),
                            Text(
                                '$completed de ${active.length} jogadas concluídas'),
                            const SizedBox(height: 10),
                            LinearProgressIndicator(
                                value: active.isEmpty
                                    ? 1
                                    : completed / active.length),
                            if (pendingNames.isNotEmpty)
                              Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Text('Pendentes: $pendingNames')),
                          ]))),
              const SizedBox(height: 12),
              ...active.map((player) {
                final status =
                    byPlayer[player.id]?.status ?? PlayerRoundState.pending;
                return Card(
                    child: ListTile(
                  leading: CircleAvatar(
                      backgroundColor: Color(player.colorValue),
                      child: Text(player.name.substring(0, 1).toUpperCase(),
                          style: const TextStyle(color: Colors.white))),
                  title: Text(player.name),
                  subtitle: Text(status == PlayerRoundState.completed
                      ? 'Jogada concluída'
                      : status == PlayerRoundState.skipped
                          ? 'Jogada dispensada'
                          : 'Pendente'),
                  trailing: widget.isHost
                      ? PopupMenuButton<PlayerRoundState>(
                          onSelected: (value) => _set(player, value),
                          itemBuilder: (_) => const [
                                PopupMenuItem(
                                    value: PlayerRoundState.completed,
                                    child: Text('Marcar concluída')),
                                PopupMenuItem(
                                    value: PlayerRoundState.pending,
                                    child: Text('Reabrir jogada')),
                                PopupMenuItem(
                                    value: PlayerRoundState.skipped,
                                    child: Text('Dispensar jogada'))
                              ])
                      : Icon(
                          status == PlayerRoundState.pending
                              ? Icons.hourglass_empty
                              : Icons.check_circle,
                          color: status == PlayerRoundState.pending
                              ? Colors.orange
                              : Colors.green),
                ));
              }),
              if (widget.isHost)
                Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: FilledButton.icon(
                        onPressed: round.canFinish ? _finish : null,
                        icon: const Icon(Icons.skip_next),
                        label: const Text('Finalizar rodada'))),
              if (!widget.isHost &&
                  widget.playerId != null &&
                  byPlayer[widget.playerId]?.status == PlayerRoundState.pending)
                Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: FilledButton.icon(
                        onPressed: _completeMyTurn,
                        icon: const Icon(Icons.check),
                        label: const Text('Finalizar minha jogada'))),
            ])));
  }
}
