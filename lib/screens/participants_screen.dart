import 'package:flutter/material.dart';

import '../models/game_state.dart';

class ParticipantsScreen extends StatelessWidget {
  const ParticipantsScreen({super.key, required this.state});
  final GameState state;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Participantes')),
        body: ListView.separated(
          padding: const EdgeInsets.all(18),
          itemCount: state.players.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final player = state.players[index];
            return Card(
              color: player.isEliminated ? Colors.grey.shade100 : null,
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Color(player.colorValue),
                  child:
                      Text(player.avatar, style: const TextStyle(fontSize: 22)),
                ),
                title: Text(player.name,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(player.isEliminated
                    ? 'Participação encerrada'
                    : player.balanceCents < 0
                        ? 'Conta no negativo • sugerir negociação, hipoteca ou encerramento'
                        : 'Participante ativo'),
                trailing: Icon(player.isEliminated
                    ? Icons.person_off_outlined
                    : Icons.verified_user_outlined),
              ),
            );
          },
        ),
      );
}
