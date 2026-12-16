import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/tv_connection.dart';

/// Connection states exposed to the UI.
enum TvConnectionState {
  disconnected,
  connecting,
  waitingForApproval, // TV is showing the Allow / Deny prompt on screen
  connected,
  error,
}

/// Manages the WebSocket connection to a Samsung Smart TV (Tizen 2016+).
///
/// Pairing flow:
///   1. First connect: ws://TV_IP:8001 without a token.
///      The TV shows an Allow / Deny prompt on screen.
///   2. The user taps Allow; the TV sends data.token in the connect event.
///   3. Token is persisted; reconnects use wss://TV_IP:8002?token=TOKEN.
///
/// Send key presses with [sendKey] using constants from RemoteKey.
class SamsungTvService extends ChangeNotifier {
  static const _kIpKey = 'tv_ip';
  static const _kTokenKey = 'tv_token';
  static const String _appName = 'Samsung TV Remote';

  TvConnectionState _state = TvConnectionState.disconnected;
  TvConnectionState get state => _state;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  TvConnection? _connection;
  TvConnection? get connection => _connection;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;


  // ── Persistence ───────────────────────────────────────────────────────────

  /// Load the last saved IP and token from device storage.
  Future<void> loadSavedConnection() async {
    final prefs = await SharedPreferences.getInstance();
    final ip = prefs.getString(_kIpKey);
    final token = prefs.getString(_kTokenKey);
    if (ip != null) {
      _connection = TvConnection(ip: ip, token: token);
      notifyListeners();
    }
  }

  Future<void> _saveConnection(TvConnection conn) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kIpKey, conn.ip);
    if (conn.token != null) {
      await prefs.setString(_kTokenKey, conn.token!);
    } else {
      // No token for this TV (new IP or rejected pairing): drop any stale
      // token so it is never sent to a different TV.
      await prefs.remove(_kTokenKey);
    }
    _connection = conn;
  }

  /// Remove stored IP and token (call before connecting to a different TV).
  /// Clears only the pairing token; the saved IP stays.
  Future<void> clearSavedConnection() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kTokenKey);
    if (_connection != null) _connection = TvConnection(ip: _connection!.ip);
    notifyListeners();
  }

  Future<void> saveIp(String ip) async {
    if (ip.trim().isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kIpKey, ip.trim());
  }

  // ── Connection ────────────────────────────────────────────────────────────

  /// Connect to the TV at [ip]. Uses the saved token when available.
  Future<void> connect(String ip) async {
    await disconnect();
    _setState(TvConnectionState.connecting);

    // The pairing token belongs to one TV: only reuse it for the same IP.
    // A different IP (router reassigned it, or another TV) pairs fresh.
    final token = (_connection != null && _connection!.ip == ip)
        ? _connection!.token
        : null;
    final name = base64Encode(utf8.encode(_appName));
    final Uri uri;
    if (token != null && token.isNotEmpty) {
      uri = Uri.parse(
        'wss://$ip:8002/api/v2/channels/samsung.remote.control?name=$name&token=$token',
      );
    } else {
      // Newer Samsung TVs reject plain ws://8001 pairing; pair over
      // wss://8002 (self-signed cert accepted below) and tap Allow on TV.
      uri = Uri.parse(
        'wss://$ip:8002/api/v2/channels/samsung.remote.control?name=$name',
      );
      _setState(TvConnectionState.waitingForApproval);
    }

    try {
      // Samsung TVs use a self-signed certificate on port 8002.
      final client = HttpClient()
        ..badCertificateCallback = (cert, host, port) => host == ip;
      _channel = IOWebSocketChannel.connect(uri, customClient: client);
      _subscription = _channel!.stream.listen(
        (message) => _handleMessage(ip, message),
        onError: (Object e) {
          _saveConnection(TvConnection(ip: ip));
          _setError('الشاشة رفضت الاتصال. اتأكد إن الشاشة شغالة، والموبايل والشاشة على نفس الواي فاي، وإن الـIP هو اللي ظاهر في إعدادات الشاشة دلوقتي، وبعدين دوس اتصال ووافق على الشاشة.');
        },
        onDone: () {
          if (_state == TvConnectionState.connected ||
              _state == TvConnectionState.waitingForApproval) {
            _setState(TvConnectionState.disconnected);
          }
        },
      );
      await _saveConnection(TvConnection(ip: ip, token: token));
    } catch (e) {
      _setError('Could not connect: $e');
    }
  }

  void _handleMessage(String ip, dynamic message) {
    try {
      final data = jsonDecode(message as String) as Map<String, dynamic>;
      final event = data['event'] as String?;
      if (event == 'ms.channel.connect') {
        final inner = data['data'] as Map<String, dynamic>?;
        final token = inner?['token'] as String?;
        if (token != null) {
          _saveConnection(TvConnection(ip: ip, token: token));
        }
        _setState(TvConnectionState.connected);
      } else if (event == 'ms.channel.unauthorized') {
        // Stale/rejected token: clear it so the next connect re-pairs
        // from scratch (ws://8001 + Allow prompt on the TV).
        _saveConnection(TvConnection(ip: ip));
        _setError(
          'TV rejected the saved pairing. Connect again and tap Allow on the TV.',
        );
      }
    } catch (_) {
      // Ignore non-JSON keepalive frames.
    }
  }

  /// Launch YouTube on the TV (Samsung app id 111299001912).
  Future<void> launchYouTube() async {
    final ip = _connection?.ip;
    if (ip == null) return;
    final client = HttpClient()
      ..badCertificateCallback = (cert, host, port) => host == ip;
    try {
      final req = await client.postUrl(
          Uri.parse('http://$ip:8001/api/v2/applications/111299001912'));
      final res = await req.close();
      await res.drain<void>();
    } catch (_) {
      // Older TVs may need the websocket launch event instead.
      _channel?.sink.add(jsonEncode({
        'method': 'ms.channel.emit',
        'params': {
          'event': 'ed.apps.launch',
          'to': 'host',
          'data': {'appId': '111299001912', 'action_type': 'NATIVE_LAUNCH'},
        },
      }));
    } finally {
      client.close();
    }
  }

  Future<void> disconnect() async {
    await _subscription?.cancel();
    _subscription = null;
    await _channel?.sink.close();
    _channel = null;
    if (_state != TvConnectionState.disconnected) {
      _setState(TvConnectionState.disconnected);
    }
  }

  // ── Remote commands ───────────────────────────────────────────────────────

  /// Send a remote key press (see RemoteKey constants).
  /// Trial macro toward Broadcasting > Manual Tuning.
  /// v1 landed in General > Accessibility; v2 moves one tab toward
  /// Broadcasting before entering. Adjusted from Ahmed's report.
  Future<void> openManualTuning() async {
    sendKey('KEY_MENU');
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    sendKey('KEY_LEFT');
    await Future<void>.delayed(const Duration(milliseconds: 600));
    sendKey('KEY_ENTER');
    await Future<void>.delayed(const Duration(milliseconds: 1000));
    sendKey('KEY_DOWN');
    await Future<void>.delayed(const Duration(milliseconds: 400));
    sendKey('KEY_ENTER');
  }

  void sendKey(String key) {
    if (_channel == null || _state != TvConnectionState.connected) return;
    final payload = jsonEncode({
      'method': 'ms.remote.control',
      'params': {
        'Cmd': 'Click',
        'DataOfCmd': key,
        'Option': 'false',
        'TypeOfRemote': 'SendRemoteKey',
      },
    });
    _channel!.sink.add(payload);
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  void _setState(TvConnectionState state) {
    _state = state;
    if (state != TvConnectionState.error) _errorMessage = null;
    notifyListeners();
  }

  void _setError(String message) {
    _state = TvConnectionState.error;
    _errorMessage = message;
    notifyListeners();
  }
}
