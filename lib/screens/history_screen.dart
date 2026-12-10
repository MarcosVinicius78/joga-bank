import 'package:flutter/material.dart';
import '../services/banking_service.dart';
import 'host_screen.dart';
import 'history_statistics_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _banking = BankingService();
  late Future<List<GameHistorySummary>> _history;

  @override
  void initState() {
    super.initState();
    _history = _banking.listGameHistory();
  }

  String _duration(Duration value) {
    if (value.inHours > 0)
      return '${value.inHours}h ${value.inMinutes.remainder(60)}min';
    return '${value.inMinutes}min';
  }

  String _money(int cents) =>
      'R\$ ${(cents / 100).toStringAsFixed(2).replaceAll('.', ',')}';

  Future<void> _details(GameHistorySummary game) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 24),
          shrinkWrap: true,
          children: [
            Text(game.name,
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(game.status == 'ended'
                ? 'Partida encerrada'
                : 'Partida em andamento'),
            const Divider(height: 28),
            ListTile(
                leading: const Icon(Icons.emoji_events_outlined),
                title: const Text('Vencedor'),
                subtitle: Text(game.winnerName ?? 'Ainda não definido')),
            ListTile(
                leading: const Icon(Icons.timer_outlined),
                title: const Text('Duração'),
                subtitle: Text(_duration(game.duration))),
            ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: const Text('Movimentações'),
                subtitle: Text(
                    '${game.transactionCount} operações • ${_money(game.totalMovedCents)} movimentados')),
            const SizedBox(height: 8),
            Text('Saldos finais',
                style: Theme.of(context).textTheme.titleMedium),
            ...game.finalBalances.entries.map((entry) => ListTile(
                dense: true,
                title: Text(entry.key),
                trailing: Text(_money(entry.value),
                    style: const TextStyle(fontWeight: FontWeight.bold)))),
            if (game.status == 'ended')
              FilledButton.icon(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => HistoryStatisticsScreen(game: game))),
                icon: const Icon(Icons.insights_outlined),
                label: const Text('Ver ranking e estatísticas'),
              ),
            if (game.status == 'active')
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => HostScreen(
                              resume: true, resumeGameId: game.gameId)));
                },
                icon: const Icon(Icons.play_arrow),
                label: const Text('Retomar partida'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Histórico de partidas')),
        body: FutureBuilder<List<GameHistorySummary>>(
          future: _history,
          builder: (context, snapshot) {
            if (!snapshot.hasData)
              return const Center(child: CircularProgressIndicator());
            final games = snapshot.data!;
            if (games.isEmpty)
              return const Center(child: Text('Nenhuma partida salva ainda.'));
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: games.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, index) {
                final game = games[index];
                final ended = game.status == 'ended';
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(16),
                    leading: CircleAvatar(
                        child: Icon(ended ? Icons.check : Icons.play_arrow)),
                    title: Text(game.name,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                        '${ended ? 'Encerrada' : 'Em andamento'} • ${game.transactionCount} movimentações\nVencedor: ${game.winnerName ?? 'em disputa'}'),
                    isThreeLine: true,
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _details(game),
                  ),
                );
              },
            );
          },
        ),
      );
}
