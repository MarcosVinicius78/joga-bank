import 'package:flutter/material.dart';

import '../models/game_state.dart';
import '../services/local_server.dart';
import 'host_approvals_screen.dart';
import 'financial_settings_screen.dart';
import 'participants_screen.dart';
import 'round_screen.dart';
import 'taxes_screen.dart';
import 'rule_packages_screen.dart';

class HostManagementScreen extends StatelessWidget {
  const HostManagementScreen({
    super.key,
    required this.gameId,
    required this.state,
    required this.server,
    required this.onShowQr,
    required this.onEndGame,
  });

  final String gameId;
  final GameState state;
  final LocalServer server;
  final VoidCallback onShowQr;
  final Future<void> Function() onEndGame;

  void _open(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF5F8F7),
        appBar: AppBar(title: const Text('Gerenciar partida')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: const Color(0xFF102A43),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24)),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    const Icon(Icons.admin_panel_settings_outlined,
                        color: Colors.white, size: 34),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'Painel do anfitrião\nRodada ${state.currentRound}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            _sectionTitle('Aprovações e controle', Icons.verified_outlined),
            _managementAction(
              context,
              Icons.fact_check_outlined,
              'Aprovar transações',
              'Empréstimos, investimentos e recompensas pendentes',
              () => _open(
                  context, HostApprovalsScreen(gameId: gameId, server: server)),
            ),
            _managementAction(
              context,
              Icons.flag_outlined,
              'Gerenciar rodadas',
              'Avançar a rodada e acompanhar a conclusão dos jogadores',
              () => _open(
                  context,
                  RoundScreen(
                      gameId: gameId,
                      isHost: true,
                      server: server,
                      initialState: state)),
            ),
            const SizedBox(height: 14),
            _sectionTitle('Configurações da partida', Icons.tune_rounded),
            _managementAction(
              context,
              Icons.receipt_long_outlined,
              'Impostos e tributos',
              'Criar e configurar cobranças por saldo e rodadas',
              () => _open(context,
                  TaxesScreen(gameId: gameId, isHost: true, server: server)),
            ),
            _managementAction(
              context,
              Icons.settings_outlined,
              'Configuração financeira',
              'Empréstimos, investimentos e recompensas',
              () => _open(context,
                  FinancialSettingsScreen(gameId: gameId, server: server)),
            ),
            _managementAction(
              context,
              Icons.groups_outlined,
              'Participantes',
              'Consultar jogadores e status da partida',
              () => _open(context, ParticipantsScreen(state: state)),
            ),
            _managementAction(
              context,
              Icons.rule_folder_outlined,
              'Pacotes de regras',
              'Aplicar e consultar regras da partida',
              () => _open(context, RulePackagesScreen(gameId: gameId)),
            ),
            _managementAction(
              context,
              Icons.qr_code_2,
              'Mostrar QR Code',
              'Permitir que novos jogadores entrem na partida',
              onShowQr,
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onEndGame,
              icon: const Icon(Icons.stop_circle_outlined),
              label: const Text('Encerrar partida'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red.shade700,
                minimumSize: const Size.fromHeight(52),
                side: BorderSide(color: Colors.red.shade300),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ],
        ),
      );

  Widget _sectionTitle(String title, IconData icon) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 4),
        child: Row(children: [
          Icon(icon, color: const Color(0xFF167C5A), size: 20),
          const SizedBox(width: 8),
          Text(title,
              style: const TextStyle(
                  color: Color(0xFF102A43), fontWeight: FontWeight.w800)),
        ]),
      );

  Widget _managementAction(BuildContext context, IconData icon, String title,
          String subtitle, VoidCallback onTap) =>
      Card(
        color: Colors.white,
        elevation: 0,
        child: ListTile(
          onTap: onTap,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
          leading: CircleAvatar(
              backgroundColor: const Color(0xFFE5F7EF),
              foregroundColor: const Color(0xFF167C5A),
              child: Icon(icon)),
          title:
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
        ),
      );
}
