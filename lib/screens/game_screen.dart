import 'dart:async';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../models/game_state.dart';
import '../models/round_models.dart';
import '../services/banking_service.dart';
import '../services/local_server.dart';
import '../services/round_service.dart';
import 'financial_screen.dart';
import 'financial_operation_screen.dart';
import 'avatar_screen.dart';
import 'ranking_screen.dart';
import 'host_management_screen.dart';
import '../services/tax_service.dart';
import 'participants_screen.dart';

class GameScreenArguments {
  const GameScreenArguments({
    required this.gameId,
    required this.isHost,
    required this.host,
    required this.token,
    this.server,
    this.client,
    this.initialState,
    this.playerId,
  });
  final String gameId;
  final bool isHost;
  final String host;
  final String token;
  final LocalServer? server;
  final LocalClient? client;
  final GameState? initialState;
  final String? playerId;
}

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.args});
  final GameScreenArguments args;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  final _banking = BankingService();
  final _taxes = TaxService();
  GameState? _state;
  bool _loading = true;
  String? _error;
  StreamSubscription<GameState>? _stateSubscription;
  StreamSubscription<PairingRequest>? _pairingSubscription;

  @override
  void initState() {
    super.initState();
    if (widget.args.initialState != null) {
      _state = widget.args.initialState;
      _loading = false;
    }
    if (widget.args.isHost) {
      _loadHost();
      _stateSubscription = widget.args.server?.states.listen((state) {
        if (mounted) setState(() => _state = state);
      });
      _pairingSubscription =
          widget.args.server?.pairingRequests.listen(_reviewPairing);
    } else {
      _stateSubscription = widget.args.client?.states.listen((state) {
        if (mounted) {
          setState(() {
            _state = state;
            _loading = false;
            _error = null;
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _stateSubscription?.cancel();
    _pairingSubscription?.cancel();
    if (widget.args.isHost) {
      widget.args.server?.stop();
    } else {
      widget.args.client?.disconnect();
    }
    super.dispose();
  }

  Future<void> _reviewPairing(PairingRequest request) async {
    if (!mounted) return;
    final approve = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Novo celular aguardando aprovação'),
        content:
            Text('Associar este celular ao jogador ${request.playerName}?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Recusar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Aprovar')),
        ],
      ),
    );
    if (approve == true) {
      await widget.args.server?.approve(request);
    } else {
      widget.args.server?.reject(request);
    }
  }

  Future<void> _eliminatePlayer(PlayerAccount player) async {
    if (!widget.args.isHost || player.isEliminated) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Encerrar participação'),
        content: Text(
            'Encerrar a participação de ${player.name}? O saldo e o histórico serão preservados.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Encerrar jogador')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final next = await _banking.eliminatePlayer(
          gameId: widget.args.gameId, playerId: player.id);
      widget.args.server?.broadcastState(next);
      if (mounted) setState(() => _state = next);
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _endGame() async {
    if (!widget.args.isHost) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Encerrar partida'),
        content: const Text(
            'A partida será arquivada com os saldos, vencedor e estatísticas. Essa ação não pode ser desfeita.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Encerrar partida')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final next = await _banking.endGame(widget.args.gameId);
      widget.args.server?.broadcastState(next);
      if (!mounted) return;
      setState(() => _state = next);
      if (!mounted) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(builder: (_) => RankingScreen(state: next)),
      );
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  // ignore: unused_element
  String _summaryText(GameState state) {
    final ranked = [...state.players]
      ..sort((a, b) => b.balanceCents.compareTo(a.balanceCents));
    final winner = ranked.isEmpty ? null : ranked.first;
    final total =
        state.history.fold<int>(0, (sum, item) => sum + item.amountCents);
    return [
      if (winner != null)
        'Vencedor: ${winner.name} (${_money(winner.balanceCents, state.currencySymbol)})',
      'Participantes: ${state.players.length}',
      'Movimentações: ${state.history.length}',
      'Total movimentado: ${_money(total, state.currencySymbol)}',
    ].join('\n');
  }

  Future<void> _loadHost() async {
    try {
      final state = await _banking.getState(widget.args.gameId);
      if (mounted)
        setState(() {
          _state = state;
          _loading = false;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          _error = e.toString();
          _loading = false;
        });
    }
  }

  Future<void> _refreshHost() async {
    if (!widget.args.isHost) return;
    final state = await _banking.getState(widget.args.gameId);
    if (mounted) setState(() => _state = state);
  }

  Future<void> _showJoinQr() async {
    if (!widget.args.isHost) return;
    final payload = 'BID|${widget.args.host}|4040|${widget.args.token}';
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.qr_code_2),
            SizedBox(width: 10),
            Text('Convidar participantes'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Peça para cada participante escanear este código no próprio celular.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              QrImageView(data: payload, size: 230),
              const SizedBox(height: 14),
              SelectableText(
                '${widget.args.host}:4040',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              const Text(
                'O anfitrião continuará aprovando cada celular associado a um jogador.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  Future<void> _operation({
    required String type,
    required Map<String, dynamic> payload,
  }) async {
    try {
      if (widget.args.isHost) {
        GameState next;
        final id = const Uuid().v4();
        if (type == 'TRANSFER') {
          next = await _banking.transfer(
            gameId: widget.args.gameId,
            fromPlayerId: payload['fromPlayerId'] as String,
            toPlayerId: payload['toPlayerId'] as String,
            amountCents: payload['amountCents'] as int,
            description: payload['description'] as String,
            operationId: id,
          );
          final sender = next.players
              .firstWhere((player) => player.id == payload['fromPlayerId']);
          await _taxes.applyTransferTaxes(
              gameId: widget.args.gameId,
              playerId: payload['fromPlayerId'] as String,
              amountCents: payload['amountCents'] as int,
              transferId: id,
              balanceCents: sender.balanceCents);
          next = await _banking.getState(widget.args.gameId);
        } else {
          next = await _banking.bankOperation(
            gameId: widget.args.gameId,
            playerId: payload['playerId'] as String,
            amountCents: payload['amountCents'] as int,
            credit: type == 'BANK_CREDIT',
            description: payload['description'] as String,
            operationId: id,
          );
        }
        if (mounted) setState(() => _state = next);
      } else {
        widget.args.client!.send(type, payload);
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _showOperationScreen(
      PlayerAccount player, String operation) async {
    final amountController = TextEditingController();
    final descriptionController = TextEditingController(
      text: operation == 'TRANSFER'
          ? 'Transferência'
          : operation == 'BANK_CREDIT'
              ? 'Recebimento do banco'
              : 'Pagamento ao banco',
    );
    String? targetId;
    if (operation == 'TRANSFER' && _state!.players.length > 1) {
      targetId = _state!.players.firstWhere((p) => p.id != player.id).id;
    }
    final formKey = GlobalKey<FormState>();
    final title = operation == 'TRANSFER'
        ? 'Transferir dinheiro'
        : operation == 'BANK_CREDIT'
            ? 'Receber do banco'
            : 'Pagar ao banco';
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => FinancialOperationScreen(
          title: title,
          formKey: formKey,
          fields: [
            if (operation == 'TRANSFER')
              PlayerChoiceStrip(
                players:
                    _state!.players.where((p) => p.id != player.id).toList(),
                initialPlayerId: targetId,
                onSelected: (value) => targetId = value,
              ),
            TextFormField(
              controller: amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration:
                  const InputDecoration(labelText: 'Valor', prefixText: 'R\$ '),
              validator: (v) {
                final value = double.tryParse((v ?? '').replaceAll(',', '.'));
                if (value == null || value <= 0) {
                  return 'Informe um valor válido';
                }
                if ((value * 100).round() > 100000000000) {
                  return 'Valor muito alto';
                }
                if (operation == 'TRANSFER' && targetId == null) {
                  return 'Escolha um destinatário';
                }
                return null;
              },
            ),
            TextField(
                controller: descriptionController,
                decoration: const InputDecoration(labelText: 'Descrição')),
          ],
          onSubmit: () async {
            final amount =
                (double.parse(amountController.text.replaceAll(',', '.')) * 100)
                    .round();
            final payload = operation == 'TRANSFER'
                ? {
                    'fromPlayerId': player.id,
                    'toPlayerId': targetId,
                    'amountCents': amount,
                    'description': descriptionController.text.trim(),
                  }
                : {
                    'playerId': player.id,
                    'amountCents': amount,
                    'description': descriptionController.text.trim(),
                  };
            await _operation(type: operation, payload: payload);
            if (widget.args.isHost) await _refreshHost();
          },
        ),
      ),
    );
    amountController.dispose();
    descriptionController.dispose();
  }

  String _money(int cents, String symbol) =>
      '$symbol ${(cents / 100).toStringAsFixed(2).replaceAll('.', ',')}';

  Widget _dashboardMetric(IconData icon, String value, String label) =>
      _DashboardMetric(icon: icon, value: value, label: label);

  void _openFinancial({String? action}) {
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => FinancialScreen(
                gameId: widget.args.gameId,
                isHost: widget.args.isHost,
                playerId: widget.args.playerId,
                client: widget.args.client,
                server: widget.args.server,
                initialAction: action)));
  }

  PlayerAccount _currentPlayer() =>
      _state!.players.firstWhere((player) => player.id == widget.args.playerId,
          orElse: () => _state!.players.first);

  Future<void> _finishCurrentPlayerRound() async {
    final playerId = widget.args.playerId;
    if (playerId == null) return;
    try {
      if (widget.args.isHost) {
        await RoundService().setPlayerStatus(
            gameId: widget.args.gameId,
            playerId: playerId,
            status: PlayerRoundState.completed);
        await widget.args.server?.broadcastRound();
        await _refreshHost();
      } else {
        widget.args.client?.send('COMPLETE_TURN', {});
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Sua rodada foi marcada como concluída.')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  void _openParticipants() {
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => ParticipantsScreen(state: _state!)));
  }

  Future<void> _openAvatar() async {
    final player = _currentPlayer();
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => AvatarScreen(
          currentAvatar: player.avatar,
          onSave: (avatar) async {
            if (!widget.args.isHost && widget.args.client != null) {
              widget.args.client!.send('UPDATE_AVATAR', {'avatar': avatar});
              return;
            }
            await _banking.updatePlayerAvatar(
                gameId: widget.args.gameId,
                playerId: player.id,
                avatar: avatar);
            final next = await _banking.getState(widget.args.gameId);
            widget.args.server?.broadcastState(next);
            if (mounted) setState(() => _state = next);
          },
        ),
      ),
    );
  }

  void _openManagement() {
    if (!widget.args.isHost || widget.args.server == null || _state == null) {
      return;
    }
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => HostManagementScreen(
                  gameId: widget.args.gameId,
                  state: _state!,
                  server: widget.args.server!,
                  onShowQr: _showJoinQr,
                  onEndGame: _endGame,
                )));
  }

  Widget _quickAction(
      IconData icon, String label, Color color, VoidCallback onPressed,
      {bool emphasized = false}) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 100,
            height: 78,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: emphasized
                    ? Border.all(color: const Color(0xFF167C5A), width: 2)
                    : null),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: const Color(0xFF102A43), size: 23),
                const SizedBox(height: 4),
                Text(label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: const Color(0xFF102A43),
                        fontSize: 11,
                        fontWeight:
                            emphasized ? FontWeight.w800 : FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_state == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Partida')),
        body:
            Center(child: Text(_error ?? 'Aguardando estado do anfitrião...')),
      );
    }
    final state = _state!;
    final currentPlayer = _currentPlayer();
    final currentHistory = state.history.where((entry) =>
        entry.fromPlayerName == currentPlayer.name ||
        entry.toPlayerName == currentPlayer.name);
    return Scaffold(
      appBar: AppBar(
        title: Text(state.name),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Opções da partida',
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              if (value == 'avatar') _openAvatar();
              if (value == 'refresh') _refreshHost();
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                  value: 'avatar', child: Text('Personalizar avatar')),
              const PopupMenuItem(value: 'refresh', child: Text('Atualizar')),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshHost,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.args.isHost)
              Card(
                color: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Row(children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: null,
                        icon: const Icon(Icons.person_outline),
                        label: const Text('Minha conta'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFE5F7EF),
                          foregroundColor: const Color(0xFF167C5A),
                          disabledBackgroundColor: const Color(0xFFE5F7EF),
                          disabledForegroundColor: const Color(0xFF167C5A),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _openManagement,
                        icon: const Icon(Icons.admin_panel_settings_outlined),
                        label: const Text('Gerenciar partida'),
                      ),
                    ),
                  ]),
                ),
              ),
            if (widget.args.isHost) const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Theme.of(context).colorScheme.primary,
                    const Color(0xFF0B4F3A),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x220B4F3A),
                      blurRadius: 18,
                      offset: Offset(0, 8)),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.account_balance, color: Colors.white),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'PAINEL FINANCEIRO',
                          style:
                              Theme.of(context).textTheme.labelMedium?.copyWith(
                                    color: Colors.white70,
                                    letterSpacing: 1.4,
                                    fontWeight: FontWeight.bold,
                                  ),
                        ),
                      ),
                      const Icon(Icons.verified_user,
                          color: Colors.white70, size: 18),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'Saldo disponível da sua conta',
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: Colors.white70),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _money(currentPlayer.balanceCents, state.currencySymbol),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                          child: _dashboardMetric(Icons.person_outline,
                              currentPlayer.name, 'jogador')),
                      Expanded(
                          child: _dashboardMetric(Icons.receipt_long_outlined,
                              '${state.history.length}', 'movimentações')),
                      if (widget.args.isHost)
                        Expanded(
                          child: InkWell(
                            onTap: _showJoinQr,
                            borderRadius: BorderRadius.circular(12),
                            child: const _DashboardMetric(
                                icon: Icons.qr_code_2,
                                value: 'QR',
                                label: 'convidar'),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Card(
              color: Colors.white,
              elevation: 2,
              shadowColor: const Color(0x1A102A43),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.tonalIcon(
                  onPressed: _finishCurrentPlayerRound,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Finalizar rodada'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF102A43),
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Ações da sua conta',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 78,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _quickAction(
                                Icons.swap_horiz_rounded,
                                'Transferir',
                                const Color(0xFFE6F0FF),
                                () => _showOperationScreen(
                                    _currentPlayer(), 'TRANSFER')),
                            _quickAction(
                                Icons.account_balance_wallet_rounded,
                                'Receber',
                                const Color(0xFFE5F7EF),
                                () => _showOperationScreen(
                                    _currentPlayer(), 'BANK_CREDIT')),
                            _quickAction(
                                Icons.payments_rounded,
                                'Pagar ao banco',
                                const Color(0xFFFFF1E6),
                                () => _showOperationScreen(
                                    _currentPlayer(), 'BANK_PAYMENT')),
                            _quickAction(
                                Icons.savings_outlined,
                                'Investir',
                                const Color(0xFFE8F7F0),
                                () => _openFinancial(action: 'investment')),
                            _quickAction(
                                Icons.request_quote,
                                'Empréstimo',
                                const Color(0xFFEAF1FF),
                                () => _openFinancial(action: 'loan')),
                            _quickAction(
                                Icons.account_balance_outlined,
                                'Central financeira',
                                const Color(0xFFE9EEF2),
                                () => _openFinancial()),
                            _quickAction(
                                Icons.emoji_events_rounded,
                                'Receber recompensa',
                                const Color(0xFFFFE9A8),
                                () => _openFinancial(action: 'reward'),
                                emphasized: true),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      elevation: 0,
                      color: const Color(0xFFF2F6F8),
                      child: ListTile(
                        leading: const Icon(Icons.groups_outlined),
                        title: const Text('Participantes'),
                        subtitle: const Text('Consultar nomes e status'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _openParticipants,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            if (widget.args.playerId == null) ...[
              Text('Participantes (saldos protegidos)',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              ...state.players.map((player) => Card(
                    color: player.isEliminated ? Colors.grey.shade100 : null,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        children: [
                          Row(children: [
                            CircleAvatar(
                              backgroundColor: Color(player.colorValue),
                              child: Text(
                                  player.name.isNotEmpty
                                      ? player.name[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(color: Colors.white)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Text(player.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600))),
                            Text(
                                player.isEliminated
                                    ? 'Encerrado'
                                    : player.id == widget.args.playerId
                                        ? _money(player.balanceCents,
                                            state.currencySymbol)
                                        : 'Saldo protegido',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: player.balanceCents < 0
                                          ? Colors.red
                                          : Colors.green[800],
                                    )),
                          ]),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (widget.args.isHost && !player.isEliminated)
                                TextButton.icon(
                                  onPressed: () => _eliminatePlayer(player),
                                  icon: const Icon(Icons.person_off_outlined),
                                  label: const Text('Encerrar jogador'),
                                ),
                              FilledButton.tonalIcon(
                                onPressed: state.status != 'active' ||
                                        player.isEliminated
                                    ? null
                                    : () => _showOperationScreen(
                                        player, 'BANK_CREDIT'),
                                icon: const Icon(Icons.add),
                                label: const Text('Receber'),
                              ),
                              FilledButton.tonalIcon(
                                onPressed: state.status != 'active' ||
                                        player.isEliminated
                                    ? null
                                    : () => _showOperationScreen(
                                        player, 'BANK_PAYMENT'),
                                icon: const Icon(Icons.remove),
                                label: const Text('Pagar ao banco'),
                              ),
                              FilledButton.tonalIcon(
                                onPressed: state.status != 'active' ||
                                        player.isEliminated
                                    ? null
                                    : () => _showOperationScreen(
                                        player, 'TRANSFER'),
                                icon: const Icon(Icons.swap_horiz),
                                label: const Text('Transferir'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )),
            ],
            if (widget.args.playerId == null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.groups_outlined),
                  title: const Text('Participantes'),
                  subtitle:
                      const Text('Consultar nomes e status dos jogadores'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _openParticipants,
                ),
              ),
            const SizedBox(height: 18),
            Text('Últimas movimentações',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            if (currentHistory.isEmpty)
              const Card(
                  child: Padding(
                padding: EdgeInsets.all(18),
                child: Text('Nenhuma movimentação registrada.'),
              )),
            ...currentHistory.map((entry) => ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  leading: CircleAvatar(
                    child: Icon(entry.type == 'BANK_CREDIT'
                        ? Icons.add
                        : entry.type == 'BANK_PAYMENT'
                            ? Icons.remove
                            : Icons.swap_horiz),
                  ),
                  title: Text(entry.description),
                  subtitle: Text(
                      '${entry.fromPlayerName ?? 'Banco'} → ${entry.toPlayerName ?? 'Banco'}'),
                  trailing:
                      Text(_money(entry.amountCents, state.currencySymbol)),
                )),
          ],
        ),
      ),
    );
  }
}

class _DashboardMetric extends StatelessWidget {
  const _DashboardMetric(
      {required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Icon(icon, color: Colors.white70, size: 20),
          const SizedBox(width: 7),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value,
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
              Text(label,
                  style: const TextStyle(color: Colors.white70, fontSize: 11)),
            ],
          ),
        ],
      );
}
