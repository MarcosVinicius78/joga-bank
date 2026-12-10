import 'package:flutter/material.dart';

import '../models/game_state.dart';

class RankingScreen extends StatelessWidget {
  const RankingScreen({super.key, required this.state});

  final GameState state;

  String _money(int cents) =>
      '${state.currencySymbol} ${(cents / 100).toStringAsFixed(2).replaceAll('.', ',')}';

  @override
  Widget build(BuildContext context) {
    final ranking = [...state.players]
      ..sort((a, b) => b.balanceCents.compareTo(a.balanceCents));
    final transactions = <String, int>{
      for (final player in state.players) player.id: 0
    };
    for (final entry in state.history) {
      if (entry.fromPlayerName != null) {
        final player = state.players
            .where((p) => p.name == entry.fromPlayerName)
            .firstOrNull;
        if (player != null)
          transactions[player.id] = transactions[player.id]! + 1;
      }
      if (entry.toPlayerName != null) {
        final player = state.players
            .where((p) => p.name == entry.toPlayerName)
            .firstOrNull;
        if (player != null)
          transactions[player.id] = transactions[player.id]! + 1;
      }
    }
    final totalTransactions = state.history.length;
    final richest = ranking.firstOrNull;
    List<PlayerAccount>? mostActive;
    if (state.players.isNotEmpty) {
      mostActive = [...state.players];
      mostActive
          .sort((a, b) => transactions[b.id]!.compareTo(transactions[a.id]!));
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F8F7),
      appBar: AppBar(title: const Text('Ranking e estatísticas')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: const Color(0xFF102A43),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  const Icon(Icons.insights_rounded,
                      color: Colors.white, size: 34),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Desempenho da partida\nRodada ${state.currentRound}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
                child: _statCard(Icons.groups_outlined,
                    '${state.players.length}', 'Jogadores')),
            const SizedBox(width: 10),
            Expanded(
                child: _statCard(Icons.swap_horiz_rounded, '$totalTransactions',
                    'Transações')),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
                child: _statCard(Icons.emoji_events_outlined,
                    richest?.name ?? '-', 'Líder atual')),
            const SizedBox(width: 10),
            Expanded(
                child: _statCard(Icons.bolt_outlined,
                    mostActive?.firstOrNull?.name ?? '-', 'Mais ativo')),
          ]),
          const SizedBox(height: 22),
          Text('Classificação',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          ...ranking.asMap().entries.map((entry) {
            final position = entry.key + 1;
            final player = entry.value;
            return Card(
              color: Colors.white,
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Color(player.colorValue),
                  child:
                      Text(player.avatar, style: const TextStyle(fontSize: 22)),
                ),
                title: Text('$positionº  ${player.name}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                    '${player.laps} volta(s) • ${transactions[player.id]} transações'),
                trailing: Text(_money(player.balanceCents),
                    style: TextStyle(
                        color: player.balanceCents < 0
                            ? Colors.red
                            : const Color(0xFF167C5A),
                        fontWeight: FontWeight.w800)),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _statCard(IconData icon, String value, String label) => Card(
        color: Colors.white,
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: const Color(0xFF167C5A)),
              const SizedBox(height: 8),
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Color(0xFF102A43), fontWeight: FontWeight.w800)),
              Text(label, style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      );
}
