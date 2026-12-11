import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'network_layer.dart';
import 'token_store.dart';

// DATA - the live channel for alerts. The backend pushes "AlertRaised" and "AlertUpdated" over SignalR (a WebSocket
// with a small JSON protocol). There is no package: the protocol is a few lines, so we speak it ourselves.
//
//   1. POST /hubs/alerts/negotiate        -> the server gives us a connection token (401 = not logged in / suspended)
//   2. open ws://server/hubs/alerts?id=<token>, then send the handshake   {"protocol":"json","version":1}
//   3. every message is JSON followed by the character 0x1E.  type 1 = a call from the server, type 6 = ping (we must
//      send pings too, or the server drops us after 30 s), type 7 = the server is closing.
//
// The screens do not read the pushed alert. They listen to `changes` ("something changed") and reload the list.
class AlertLive {
  AlertLive._();
  static final AlertLive instance = AlertLive._();

  static const _separator = '\u001e';
  final StreamController<void> _changes = StreamController<void>.broadcast();
  Stream<void> get changes => _changes.stream;

  // The laser grid and the drones are pushed on the same channel. These carry the message itself (the JSON object):
  // "LaserState" = which beams are cut now, "DroneStatusChanged" = where a drone is now.
  final StreamController<Map<String, dynamic>> _laserStates = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get laserStates => _laserStates.stream;
  final StreamController<Map<String, dynamic>> _droneStatuses = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get droneStatuses => _droneStatuses.stream;

  bool _running = false;
  int _generation = 0;
  WebSocket? _socket;

  // Called after sign-in / on sign-out.
  void start() {
    if (_running) return;
    _running = true;
    _run(++_generation);
  }

  void stop() {
    _running = false;
    _generation++;
    _socket?.close();
    _socket = null;
  }

  // Keeps the connection alive: when it drops, wait a little (1, 2, 4 ... 15 seconds) and connect again.
  Future<void> _run(int generation) async {
    var wait = 1;
    while (_running && generation == _generation) {
      final token = TokenStore.token;
      if (token == null) break;
      try {
        await _listen(token, generation);
        wait = 1;
      } on _Unauthorized {
        // The account was suspended or the token expired: the app must sign in again.
        NetworkLayer.instance.announceSessionExpired();
        break;
      } catch (_) {
        // No network, or the server closed us: try again below.
      }
      if (!_running || generation != _generation) break;
      await Future<void>.delayed(Duration(seconds: wait));
      wait = min(wait * 2, 15);
    }
    if (generation == _generation) _running = false;
  }

  Future<void> _listen(String token, int generation) async {
    // 1. negotiate
    final base = NetworkLayer.instance.serverUrl;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    final String connectionToken;
    try {
      final request = await client.postUrl(Uri.parse('$base/hubs/alerts/negotiate?negotiateVersion=1'));
      request.headers.set('Authorization', 'Bearer $token');
      final response = await request.close();
      if (response.statusCode == 401) throw _Unauthorized();
      if (response.statusCode != 200) throw const HttpException('negotiate failed');
      final json = jsonDecode(await utf8.decoder.bind(response).join()) as Map<String, dynamic>;
      connectionToken = (json['connectionToken'] ?? json['connectionId']) as String;
    } finally {
      client.close(force: true);
    }

    // 2. open the WebSocket and say hello
    final wsBase = base.replaceFirst('https://', 'wss://').replaceFirst('http://', 'ws://');
    final socket = await WebSocket.connect('$wsBase/hubs/alerts?id=${Uri.encodeQueryComponent(connectionToken)}',
        headers: {'Authorization': 'Bearer $token'});
    _socket = socket;
    socket.add('{"protocol":"json","version":1}$_separator');

    // Every 10 s: a ping, so the server keeps us. Every 20 s: a refresh for the screens (a safety net).
    var ticks = 0;
    final keepAlive = Timer.periodic(const Duration(seconds: 10), (_) {
      if (socket.readyState == WebSocket.open) socket.add('{"type":6}$_separator');
      if (++ticks % 2 == 0) _changes.add(null);
    });

    // 3. listen
    var handshakeDone = false;
    try {
      await for (final message in socket) {
        if (generation != _generation) break;
        final text = message is String ? message : utf8.decode(message as List<int>);
        for (final record in text.split(_separator).where((r) => r.isNotEmpty)) {
          final object = jsonDecode(record) as Map<String, dynamic>;
          if (!handshakeDone) {
            handshakeDone = true;
            if (object['error'] != null) throw const HttpException('handshake refused');
            _changes.add(null); // catch up on what we missed
            continue;
          }
          switch (object['type']) {
            case 1:
              final target = object['target'];
              if (target == 'AlertRaised' || target == 'AlertUpdated') _changes.add(null);
              // the message's one argument is the JSON object the server sent
              final arguments = object['arguments'] as List?;
              final payload = arguments != null && arguments.isNotEmpty ? arguments.first : null;
              if (payload is Map<String, dynamic>) {
                if (target == 'LaserState') _laserStates.add(payload);
                if (target == 'DroneStatusChanged') _droneStatuses.add(payload);
              }
            case 7:
              throw const HttpException('closed by server'); // the caller reconnects; negotiate answers 401 if suspended
          }
        }
      }
    } finally {
      keepAlive.cancel();
      await socket.close();
      if (_socket == socket) _socket = null;
    }
  }
}

class _Unauthorized implements Exception {}
