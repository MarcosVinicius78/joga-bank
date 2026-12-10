import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class SavedSession {
  const SavedSession({
    required this.gameId,
    required this.host,
    required this.port,
    required this.token,
    required this.isHost,
    this.playerId,
  });

  final String gameId;
  final String host;
  final int port;
  final String token;
  final bool isHost;
  final String? playerId;
}

class SessionStore {
  static const _gameId = 'session.gameId';
  static const _host = 'session.host';
  static const _port = 'session.port';
  static const _token = 'session.token';
  static const _isHost = 'session.isHost';
  static const _playerId = 'session.playerId';
  static const _deviceId = 'session.deviceId';

  static Future<String> deviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_deviceId);
    if (existing != null && existing.isNotEmpty) return existing;
    final value = const Uuid().v4();
    await prefs.setString(_deviceId, value);
    return value;
  }

  static Future<void> save(SavedSession session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_gameId, session.gameId);
    await prefs.setString(_host, session.host);
    await prefs.setInt(_port, session.port);
    await prefs.setString(_token, session.token);
    await prefs.setBool(_isHost, session.isHost);
    if (session.playerId == null) {
      await prefs.remove(_playerId);
    } else {
      await prefs.setString(_playerId, session.playerId!);
    }
  }

  static Future<SavedSession?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final gameId = prefs.getString(_gameId);
    final host = prefs.getString(_host);
    final token = prefs.getString(_token);
    if (gameId == null || host == null || token == null) return null;
    return SavedSession(
      gameId: gameId,
      host: host,
      port: prefs.getInt(_port) ?? 4040,
      token: token,
      isHost: prefs.getBool(_isHost) ?? false,
      playerId: prefs.getString(_playerId),
    );
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in [_gameId, _host, _port, _token, _isHost, _playerId]) {
      await prefs.remove(key);
    }
  }
}
