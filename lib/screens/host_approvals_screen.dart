import 'package:flutter/material.dart';

import '../models/financial_models.dart';
import '../models/game_state.dart';
import '../services/banking_service.dart';
import '../services/local_server.dart';

class HostApprovalsScreen extends StatefulWidget {
  const HostApprovalsScreen(
      {super.key, required this.gameId, required this.server});

  final String gameId;
  final LocalServer server;

  @override
  State<HostApprovalsScreen> createState() => _HostApprovalsScreenState();
}

class _HostApprovalsScreenState extends State<HostApprovalsScreen> {
  final _banking = BankingService();
  List<FinancialRequest> _requests = [];
  GameState? _state;
  bool _loading = true;
  String? _processing;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final state = await _banking.getState(widget.gameId);
    final requests = await _banking.pendingRequests(widget.gameId);
    if (mounted) {
      setState(() {
        _state = state;
        _requests = requests;
        _loading = false;
      });
    }
  }

  String _money(int cents) =>
      '${_state?.currencySymbol ?? 'R\$'} ${(cents / 100).toStringAsFixed(2).replaceAll('.', ',')}';

  String _type(String value) => switch (value) {
        'LOAN' => 'Empréstimo',
        'INVESTMENT' => 'Investimento',
        'ROUND_REWARD' => 'Recompensa por rodada',
        _ => value,
      };

  Future<void> _decide(FinancialRequest request, bool approve) async {
    setState(() => _processing = request.id);
    try {
      if (approve) {
        if (request.type == 'LOAN') await _banking.approveLoan(request.id);
        if (request.type == 'INVESTMENT') {
          await _banking.approveInvestment(request.id);
        }
        if (request.type == 'ROUND_REWARD') {
          await _banking.approveRoundReward(request.id);
        }
      } else {
        if (request.type == 'LOAN') {
          await _banking.rejectLoan(request.id,
              reason: 'Rejeitado pelo anfitrião');
        }
        if (request.type == 'INVESTMENT') {
          await _banking.rejectInvestment(request.id,
              reason: 'Rejeitado pelo anfitrião');
        }
        if (request.type == 'ROUND_REWARD') {
          await _banking.rejectRoundReward(request.id,
              reason: 'Rejeitado pelo anfitrião');
        }
      }
      widget.server.broadcastState(await _banking.getState(widget.gameId));
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _processing = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _state == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final names = {
      for (final player in _state!.players) player.id: player.name
    };
    return Scaffold(
      backgroundColor: const Color(0xFFF5F8F7),
      appBar: AppBar(
        title: const Text('Aprovações pendentes'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh))
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: const Color(0xFF102A43),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24)),
              child: const Padding(
                padding: EdgeInsets.all(20),
                child: Row(children: [
                  Icon(Icons.fact_check_outlined,
                      color: Colors.white, size: 34),
                  SizedBox(width: 14),
                  Expanded(
                      child: Text(
                    'Solicitações dos jogadores',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800),
                  )),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            if (_requests.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(22),
                  child: Column(children: [
                    Icon(Icons.check_circle_outline,
                        color: Color(0xFF167C5A), size: 42),
                    SizedBox(height: 10),
                    Text('Nenhuma aprovação pendente'),
                  ]),
                ),
              ),
            ..._requests.map((request) => Card(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          const Icon(Icons.person_outline,
                              color: Color(0xFF167C5A)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                                names[request.playerId] ?? request.playerId,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800)),
                          ),
                          Text(_type(request.type),
                              style: const TextStyle(
                                  color: Color(0xFF167C5A),
                                  fontWeight: FontWeight.w700)),
                        ]),
                        const SizedBox(height: 10),
                        Text(_money(request.amountCents),
                            style: const TextStyle(
                                color: Color(0xFF102A43),
                                fontSize: 20,
                                fontWeight: FontWeight.w800)),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _processing == request.id
                                  ? null
                                  : () => _decide(request, false),
                              icon: const Icon(Icons.close),
                              label: const Text('Rejeitar'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: _processing == request.id
                                  ? null
                                  : () => _decide(request, true),
                              icon: const Icon(Icons.check),
                              label: const Text('Aprovar'),
                            ),
                          ),
                        ]),
                      ],
                    ),
                  ),
                )),
          ],
        ),
      ),
    );
  }
}
