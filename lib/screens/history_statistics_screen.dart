import 'package:flutter/material.dart';

import '../services/banking_service.dart';

class HistoryStatisticsScreen extends StatelessWidget {
  const HistoryStatisticsScreen({super.key, required this.game});

  final GameHistorySummary game;

  String _money(int cents) =>
      'R\$ ${(cents / 100).toStringAsFixed(2).replaceAll('.', ',')}';

  String _duration(Duration value) {
    if (value.inHours > 0) {
      return '${value.inHours}h ${value.inMinutes.remainder(60)}min';
    }
    return '${value.inMinutes}min';
  }

  @override
  Widget build(BuildContext context) {
    final ranking = game.finalBalances.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Scaffold(
      backgroundColor: const Color(0xFFF5F8F7),
      appBar: AppBar(title: const Text('Estatísticas da partida')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: const Color(0xFF102A43),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.emoji_events_rounded,
                      color: Colors.amber, size: 34),
                  const SizedBox(height: 10),
                  Text(game.winnerName ?? 'Vencedor não definido',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  const Text('Vencedor da partida',
                      style: TextStyle(color: Colors.white70)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
                child: _stat(
                    Icons.timer_outlined, _duration(game.duration), 'Duração')),
            const SizedBox(width: 10),
            Expanded(
                child: _stat(Icons.swap_horiz_rounded,
                    '${game.transactionCount}', 'Transações')),
          ]),
          const SizedBox(height: 10),
          _stat(Icons.account_balance_wallet_outlined,
              _money(game.totalMovedCents), 'Total movimentado'),
          const SizedBox(height: 22),
          Text('Classificação final',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          ...ranking.asMap().entries.map((entry) => Card(
                color: Colors.white,
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: entry.key == 0
                        ? Colors.amber.shade700
                        : const Color(0xFFE5F7EF),
                    child: Text('${entry.key + 1}º',
                        style: TextStyle(
                            color: entry.key == 0
                                ? Colors.white
                                : const Color(0xFF167C5A),
                            fontWeight: FontWeight.w800)),
                  ),
                  title: Text(entry.value.key,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  trailing: Text(_money(entry.value.value),
                      style: const TextStyle(
                          color: Color(0xFF167C5A),
                          fontWeight: FontWeight.w800)),
                ),
              )),
        ],
      ),
    );
  }

  Widget _stat(IconData icon, String value, String label) => Card(
        color: Colors.white,
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Icon(icon, color: const Color(0xFF167C5A)),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(value,
                      style: const TextStyle(
                          color: Color(0xFF102A43),
                          fontWeight: FontWeight.w800)),
                  Text(label, style: const TextStyle(fontSize: 12)),
                ])),
          ]),
        ),
      );
}
