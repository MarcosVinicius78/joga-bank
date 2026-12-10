import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';
import '../models/game_state.dart';
import '../models/financial_models.dart';
import 'banking_service.dart';
import 'tax_service.dart';
import '../models/tax_models.dart';
import '../models/round_models.dart';
import 'round_service.dart';

class PairingRequest {
  const PairingRequest(
      {required this.deviceId,
      required this.playerId,
      required this.playerName});
  final String deviceId;
  final String playerId;
  final String playerName;
}

class LocalServer {
  LocalServer({required this.bankingService});
  final BankingService bankingService;
  late final TaxService taxService = TaxService(banking: bankingService);
  late final RoundService roundService = RoundService();
  final Set<WebSocket> _clients = {};
  final Map<String, WebSocket> _devices = {};
  final Map<String, PairingRequest> _pending = {};
  final _states = StreamController<GameState>.broadcast();
  final _rounds = StreamController<RoundSnapshot>.broadcast();
  final _pairings = StreamController<PairingRequest>.broadcast();
  Stream<GameState> get states => _states.stream;
  Stream<RoundSnapshot> get rounds => _rounds.stream;
  Stream<PairingRequest> get pairingRequests => _pairings.stream;
  HttpServer? _server;
  String? gameId;
  String? token;
  int port = 4040;
  bool get isRunning => _server != null;

  Future<String> start({required String gameId, required String token}) async {
    if (_server != null) return localAddress();
    this.gameId = gameId;
    this.token = token;
    _server =
        await HttpServer.bind(InternetAddress.anyIPv4, port, shared: true);
    _server!.listen(_handleRequest);
    return localAddress();
  }

  Future<String> localAddress() async {
    final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4, includeLoopback: false);
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        if (!address.isLoopback && address.address.startsWith('192.168.'))
          return address.address;
      }
    }
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        if (!address.isLoopback) return address.address;
      }
    }
    return '127.0.0.1';
  }

  void _handleRequest(HttpRequest request) async {
    if (request.uri.path == '/health') {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'status': 'ok'}));
      await request.response.close();
      return;
    }
    if (request.uri.path != '/ws' ||
        !WebSocketTransformer.isUpgradeRequest(request)) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    if (request.uri.queryParameters['token'] != token) {
      request.response.statusCode = HttpStatus.unauthorized;
      await request.response.close();
      return;
    }
    final socket = await WebSocketTransformer.upgrade(request);
    _clients.add(socket);
    socket.listen((data) => _handleMessage(socket, data),
        onDone: () => _remove(socket), onError: (_) => _remove(socket));
  }

  void _remove(WebSocket socket) {
    _clients.remove(socket);
    _devices.removeWhere((_, value) => identical(value, socket));
  }

  Future<void> _handleMessage(WebSocket socket, dynamic data) async {
    try {
      final message = jsonDecode(data as String) as Map<String, dynamic>;
      final type = message['type'] as String?;
      final payload = message['payload'] as Map<String, dynamic>? ?? {};
      if (type == 'HELLO') {
        final deviceId = payload['deviceId'] as String?;
        if (deviceId == null || deviceId.isEmpty)
          throw StateError('Identidade do dispositivo ausente.');
        _devices[deviceId] = socket;
        final claimed = await bankingService.playerForDevice(gameId!, deviceId);
        if (claimed != null) {
          _send(socket, {'type': 'CLAIMED', 'playerId': claimed});
          await _sendState(socket);
        } else {
          final state = await bankingService.getState(gameId!);
          _send(socket, {
            'type': 'PLAYER_OPTIONS',
            'payload': state.players
                .where((p) => !p.isEliminated)
                .map((p) => {'id': p.id, 'name': p.name})
                .toList()
          });
        }
        return;
      }
      if (type == 'CLAIM') {
        final deviceId = _devices.entries
            .where((e) => identical(e.value, socket))
            .map((e) => e.key)
            .firstOrNull;
        final playerId = payload['playerId'] as String?;
        if (deviceId == null || playerId == null)
          throw StateError('Pareamento inválido.');
        final state = await bankingService.getState(gameId!);
        final player = state.players.where((p) => p.id == playerId).firstOrNull;
        if (player == null) throw StateError('Jogador inválido.');
        final existing =
            await bankingService.deviceForPlayer(gameId!, playerId);
        if (existing != null && existing != deviceId)
          throw StateError('Este jogador já está associado a outro celular.');
        final request = PairingRequest(
            deviceId: deviceId, playerId: playerId, playerName: player.name);
        _pending[deviceId] = request;
        _pairings.add(request);
        _send(socket, {'type': 'PAIRING_PENDING'});
        return;
      }
      final deviceId = _devices.entries
          .where((e) => identical(e.value, socket))
          .map((e) => e.key)
          .firstOrNull;
      final playerId = deviceId == null
          ? null
          : await bankingService.playerForDevice(gameId!, deviceId);
      if (playerId == null)
        throw StateError('Este celular ainda não foi aprovado pelo anfitrião.');
      if (type == 'UPDATE_AVATAR') {
        await bankingService.updatePlayerAvatar(
            gameId: gameId!,
            playerId: playerId,
            avatar: payload['avatar'] as String);
        await _sendState(socket);
        return;
      }
      if (type == 'REQUEST_LOAN' ||
          type == 'REQUEST_INVESTMENT' ||
          type == 'REQUEST_REWARD' ||
          type == 'PAY_LOAN' ||
          type == 'REDEEM_INVESTMENT') {
        final requestId = type == 'REQUEST_LOAN'
            ? await bankingService.requestLoan(
                gameId: gameId!,
                playerId: playerId,
                amountCents: payload['amountCents'] as int,
                installments: payload['installments'] as int)
            : type == 'REQUEST_INVESTMENT'
                ? await bankingService.requestInvestment(
                    gameId: gameId!,
                    playerId: playerId,
                    amountCents: payload['amountCents'] as int,
                    days: payload['days'] as int,
                    productId: payload['productId'] as String?)
                : type == 'REQUEST_REWARD'
                    ? await bankingService.requestRoundReward(
                        gameId: gameId!,
                        playerId: playerId,
                        roundNumber: payload['roundNumber'] as int?)
                    : type == 'PAY_LOAN'
                        ? await bankingService
                            .payLoan(
                                loanId: payload['loanId'] as String,
                                playerId: playerId,
                                amountCents: payload['amountCents'] as int)
                            .then((_) => payload['loanId'] as String)
                        : await bankingService
                            .redeemInvestment(payload['investmentId'] as String,
                                playerId: playerId,
                                amountCents: payload['amountCents'] as int?)
                            .then((_) => payload['investmentId'] as String);
        _send(socket, {'type': 'FINANCIAL_ACK', 'requestId': requestId});
        await _sendState(socket);
        return;
      }
      final operationId = message['messageId'] as String? ?? const Uuid().v4();
      if (type == 'MOVE_PLAYER') {
        if (payload['playerId'] != playerId) {
          throw StateError('VocÃª sÃ³ pode movimentar seu prÃ³prio jogador.');
        }
        final state = await bankingService.movePlayer(
            gameId: gameId!,
            playerId: playerId,
            steps: payload['steps'] as int,
            operationId: operationId);
        _states.add(state);
        _broadcast({
          'type': 'STATE',
          'messageId': operationId,
          'payload': state.toJson()
        });
        return;
      }
      if (type == 'COMPLETE_TURN') {
        await roundService.setPlayerStatus(
            gameId: gameId!,
            playerId: playerId,
            status: PlayerRoundState.completed);
        await broadcastRound();
        return;
      }
      GameState state;
      if (type == 'TRANSFER') {
        if (payload['fromPlayerId'] != playerId)
          throw StateError('Você só pode operar sua própria conta.');
        state = await bankingService.transfer(
            gameId: gameId!,
            fromPlayerId: playerId,
            toPlayerId: payload['toPlayerId'] as String,
            amountCents: payload['amountCents'] as int,
            description: payload['description'] as String? ?? 'Transferência',
            operationId: operationId);
        final sender =
            state.players.firstWhere((player) => player.id == playerId);
        await taxService.applyTransferTaxes(
            gameId: gameId!,
            playerId: playerId,
            amountCents: payload['amountCents'] as int,
            transferId: operationId,
            balanceCents: sender.balanceCents);
        state = await bankingService.getState(gameId!);
      } else if (type == 'BANK_CREDIT' || type == 'BANK_PAYMENT') {
        if (payload['playerId'] != playerId)
          throw StateError('Você só pode operar sua própria conta.');
        state = await bankingService.bankOperation(
            gameId: gameId!,
            playerId: playerId,
            amountCents: payload['amountCents'] as int,
            credit: type == 'BANK_CREDIT',
            description:
                payload['description'] as String? ?? 'Operação bancária',
            operationId: operationId);
      } else {
        _send(socket, {'type': 'ERROR', 'message': 'Operação desconhecida.'});
        return;
      }
      _states.add(state);
      _broadcast({
        'type': 'STATE',
        'messageId': operationId,
        'payload': state.toJson()
      });
    } catch (error) {
      _send(socket, {'type': 'ERROR', 'message': error.toString()});
    }
  }

  Future<void> approve(PairingRequest request) async {
    if (_pending.remove(request.deviceId) == null) return;
    await bankingService.bindDevice(
        gameId: gameId!,
        playerId: request.playerId,
        deviceId: request.deviceId);
    final socket = _devices[request.deviceId];
    if (socket != null) {
      _send(socket, {'type': 'CLAIMED', 'playerId': request.playerId});
      await _sendState(socket);
    }
  }

  void broadcastState(GameState state) {
    _states.add(state);
    _broadcast({'type': 'STATE', 'payload': state.toJson()});
  }

  void broadcastSettings(FinancialSettings settings) {
    _broadcast({'type': 'SETTINGS', 'payload': settings.toDb()});
  }

  Future<void> broadcastTaxes() async {
    _broadcast({
      'type': 'TAXES',
      'payload':
          (await taxService.listTaxes(gameId!)).map((e) => e.toJson()).toList(),
      'assessments': (await taxService.listAssessments(gameId!))
          .map((e) => e.toJson())
          .toList(),
    });
  }

  Future<void> broadcastRound() async {
    final snapshot = await roundService.current(gameId!);
    _rounds.add(snapshot);
    _broadcast({
      'type': 'ROUND',
      'payload': snapshot.toJson(),
    });
  }

  Future<void> broadcastInvestmentProducts() async {
    _broadcast({
      'type': 'INVESTMENT_PRODUCTS',
      'payload': (await bankingService.investmentProducts(gameId!))
          .map((product) => product.toJson())
          .toList(),
    });
  }

  void reject(PairingRequest request) {
    if (_pending.remove(request.deviceId) == null) return;
    final socket = _devices[request.deviceId];
    if (socket != null)
      _send(socket,
          {'type': 'ERROR', 'message': 'Pareamento recusado pelo anfitrião.'});
  }

  Future<void> _sendState(WebSocket socket) async {
    _send(socket, {
      'type': 'STATE',
      'payload': (await bankingService.getState(gameId!)).toJson()
    });
    _send(socket, {
      'type': 'SETTINGS',
      'payload': (await bankingService.getFinancialSettings(gameId!)).toDb()
    });
    _send(socket, {
      'type': 'TAXES',
      'payload':
          (await taxService.listTaxes(gameId!)).map((e) => e.toJson()).toList(),
      'assessments': (await taxService.listAssessments(gameId!))
          .map((e) => e.toJson())
          .toList(),
    });
    _send(socket, {
      'type': 'ROUND',
      'payload': (await roundService.current(gameId!)).toJson(),
    });
    await broadcastInvestmentProducts();
  }

  void _send(WebSocket socket, Map<String, dynamic> data) {
    if (socket.readyState == WebSocket.open) socket.add(jsonEncode(data));
  }

  void _broadcast(Map<String, dynamic> data) {
    final encoded = jsonEncode(data);
    for (final c in _clients.toList()) {
      if (c.readyState == WebSocket.open) c.add(encoded);
    }
  }

  Future<void> stop() async {
    for (final client in _clients.toList()) {
      await client.close();
    }
    _clients.clear();
    await _server?.close(force: true);
    _server = null;
    await _states.close();
    await _rounds.close();
    await _pairings.close();
  }
}

class LocalClient {
  WebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  final _states = StreamController<GameState>.broadcast();
  Stream<GameState> get states => _states.stream;
  FinancialSettings? latestSettings;
  List<TaxConfiguration> latestTaxes = [];
  List<TaxAssessment> latestTaxAssessments = [];
  RoundSnapshot? latestRound;
  List<InvestmentProduct> latestInvestmentProducts = [];
  String? _host, _token, _deviceId;
  int? _port;
  bool _closed = false;
  Timer? _retry;
  void Function(GameState state)? _onState;
  void Function(String error)? _onError;
  void Function(List<Map<String, dynamic>> options)? _onOptions;
  void Function(String playerId)? _onClaimed;

  Future<void> connect(
      {required String host,
      required int port,
      required String token,
      required String deviceId,
      required void Function(GameState state) onState,
      required void Function(String error) onError,
      void Function(List<Map<String, dynamic>> options)? onOptions,
      void Function(String playerId)? onClaimed}) async {
    _host = host;
    _port = port;
    _token = token;
    _deviceId = deviceId;
    _onState = onState;
    _onError = onError;
    _onOptions = onOptions;
    _onClaimed = onClaimed;
    _closed = false;
    await _open();
  }

  Future<void> _open() async {
    final socket = await WebSocket.connect(
        'ws://$_host:$_port/ws?token=${Uri.encodeQueryComponent(_token!)}');
    _socket = socket;
    _subscription = socket.listen((data) {
      try {
        final json = jsonDecode(data as String) as Map<String, dynamic>;
        switch (json['type']) {
          case 'PLAYER_OPTIONS':
            _onOptions?.call((json['payload'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList());
            break;
          case 'CLAIMED':
            _onClaimed?.call(json['playerId'] as String);
            break;
          case 'STATE':
            final state =
                GameState.fromJson(json['payload'] as Map<String, dynamic>);
            _states.add(state);
            _onState?.call(state);
            break;
          case 'SETTINGS':
            latestSettings = FinancialSettings.fromDb(
                Map<String, Object?>.from(json['payload'] as Map));
            break;
          case 'TAXES':
            latestTaxes = (json['payload'] as List)
                .map((e) => TaxConfiguration.fromJson(
                    Map<String, dynamic>.from(e as Map)))
                .toList();
            latestTaxAssessments = (json['assessments'] as List? ?? [])
                .map((e) =>
                    TaxAssessment.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList();
            break;
          case 'ROUND':
            latestRound = RoundSnapshot.fromJson(
                Map<String, dynamic>.from(json['payload'] as Map));
            break;
          case 'INVESTMENT_PRODUCTS':
            latestInvestmentProducts = (json['payload'] as List)
                .map((e) => InvestmentProduct.fromJson(
                    Map<String, dynamic>.from(e as Map)))
                .toList();
            break;
          case 'ERROR':
            _onError?.call(json['message'] as String? ?? 'Erro desconhecido.');
            break;
        }
      } catch (error) {
        _onError?.call(error.toString());
      }
    }, onDone: _scheduleReconnect, onError: (_) => _scheduleReconnect());
    socket.add(jsonEncode({
      'type': 'HELLO',
      'payload': {'deviceId': _deviceId}
    }));
  }

  void _scheduleReconnect() {
    if (_closed || _retry?.isActive == true) return;
    _retry = Timer.periodic(const Duration(seconds: 3), (timer) async {
      try {
        await _open();
        timer.cancel();
      } catch (_) {}
    });
    _onError?.call('Conexão perdida. Tentando reconectar…');
  }

  void claim(String playerId) => _send('CLAIM', {'playerId': playerId});
  void send(String type, Map<String, dynamic> payload) => _send(type, payload);
  void _send(String type, Map<String, dynamic> payload) {
    if (_socket?.readyState != WebSocket.open)
      throw StateError('Não conectado ao anfitrião.');
    _socket!.add(jsonEncode(
        {'messageId': const Uuid().v4(), 'type': type, 'payload': payload}));
  }

  Future<void> disconnect() async {
    _closed = true;
    _retry?.cancel();
    await _subscription?.cancel();
    await _socket?.close();
    _socket = null;
    if (!_states.isClosed) await _states.close();
  }
}
