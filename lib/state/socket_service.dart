import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../services/server_config.dart';

typedef AckHandler = void Function(Map<String, dynamic> ack);

/// Thin wrapper around socket_io_client.
/// Provides typed emit helpers for every server event and
/// an on/off API for GameNotifier to subscribe.
class SocketService {
  io.Socket? _socket;
  String? _roomCode;
  bool _isHost = false;
  final _restoredStateController =
      StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get restoredStateStream =>
      _restoredStateController.stream;

  bool get isConnected => _socket?.connected ?? false;

  /// Stream that emits true/false when connection state changes.
  final _connectionController = StreamController<bool>.broadcast();
  Stream<bool> get connectionStream => _connectionController.stream;

  // ─── Connection lifecycle ─────────────────────────────────────────────────

  void connect() {
    if (_socket != null) {
      if (!_socket!.connected) {
        debugPrint('[Socket] reconnecting existing socket...');
        _socket!.connect();
      }
      return;
    }

    debugPrint('[Socket] connecting to ${ServerConfig.baseUrl}');

    _socket = io.io(
      ServerConfig.baseUrl,
      io.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .disableAutoConnect()
          .enableReconnection()
          .setReconnectionDelay(1000)
          .setReconnectionDelayMax(10000)
          .setReconnectionAttempts(999999)
          .build(),
    );

    _socket!.onConnect((_) {
      debugPrint('[Socket] CONNECTED (id: ${_socket!.id})');
      if (_roomCode == null) {
        _connectionController.add(true);
      } else {
        _restoreRoom();
      }
    });
    _socket!.onDisconnect((r) {
      debugPrint('[Socket] DISCONNECTED (reason: $r)');
      _connectionController.add(false);
    });
    _socket!.onReconnect((_) {
      debugPrint('[Socket] RECONNECTED');
    });
    _socket!.onReconnectAttempt((attempt) {
      debugPrint('[Socket] reconnect attempt #$attempt');
    });
    _socket!.onConnectError((e) {
      debugPrint('[Socket] CONNECT ERROR ($e)');
      debugPrint('[Socket] CONNECT ERROR type: ${e.runtimeType}');
    });
    _socket!.onError((e) {
      debugPrint('[Socket] ERROR ($e)');
      debugPrint('[Socket] ERROR type: ${e.runtimeType}');
    });

    _socket!.connect();
  }

  void disconnect() {
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    _roomCode = null;
  }

  void dispose() {
    disconnect();
    _connectionController.close();
    _restoredStateController.close();
  }

  void _restoreRoom() {
    final code = _roomCode;
    if (code == null) return;
    _emit(_isHost ? 'host-game' : 'join-game', code, (ack) {
      if (_socket == null || _roomCode != code) return;
      if (ack['error'] != null) {
        _connectionController.add(false);
        return;
      }
      _restoredStateController.add(ack);
      _connectionController.add(true);
    });
  }

  /// Refresh after resuming from the background, even if the socket stayed open.
  void refreshState() {
    if (!isConnected) {
      connect();
      return;
    }
    final code = _roomCode;
    if (code == null) return;
    _emit('get-state', code, (ack) {
      if (_socket == null || _roomCode != code) return;
      if (ack['error'] == null) _restoredStateController.add(ack);
    });
  }

  /// Calls [action] immediately if already connected, otherwise waits for
  /// the 'connect' event (one-shot). Calls [onError] on connect_error.
  void whenConnected(
    void Function() action, {
    void Function(dynamic)? onError,
  }) {
    if (_socket == null) {
      debugPrint(
        '[Socket] whenConnected: socket not created, call connect() first',
      );
      onError?.call('Нет соединения с сервером');
      return;
    }
    if (_socket!.connected) {
      action();
      return;
    }
    late void Function(dynamic) connectHandler;
    late void Function(dynamic) errorHandler;
    connectHandler = (_) {
      _socket?.off('connect', connectHandler);
      _socket?.off('connect_error', errorHandler);
      action();
    };
    errorHandler = (dynamic err) {
      _socket?.off('connect', connectHandler);
      _socket?.off('connect_error', errorHandler);
      onError?.call(err);
    };
    _socket!.on('connect', connectHandler);
    _socket!.on('connect_error', errorHandler);
  }

  // ─── Event subscription ───────────────────────────────────────────────────

  void on(String event, void Function(dynamic data) handler) {
    _socket?.on(event, handler);
  }

  void off(String event, [void Function(dynamic)? handler]) {
    _socket?.off(event, handler);
  }

  // ─── Raw emit ─────────────────────────────────────────────────────────────

  void _emit(String event, dynamic data, [AckHandler? ack]) {
    if (_socket == null || !_socket!.connected) {
      debugPrint('[Socket] emit "$event" skipped — not connected');
      // Try to reconnect
      if (_socket != null && !_socket!.connected) {
        _socket!.connect();
      }
      ack?.call({
        'error': 'Нет соединения с сервером. Повторите после подключения.',
      });
      return;
    }
    if (ack != null) {
      var completed = false;
      final timer = Timer(const Duration(seconds: 10), () {
        if (completed) return;
        completed = true;
        ack({'error': 'Сервер не ответил. Проверьте соединение и повторите.'});
      });
      _socket!.emitWithAck(
        event,
        data,
        ack: (response) {
          if (completed) return;
          completed = true;
          timer.cancel();
          if (response is Map) {
            ack(Map<String, dynamic>.from(response));
          } else {
            ack({});
          }
        },
      );
    } else {
      _socket!.emit(event, data);
    }
  }

  // ─── Typed host emit helpers ──────────────────────────────────────────────

  void hostGame(String code, {AckHandler? ack}) {
    _emit('host-game', code, (response) {
      if (response['error'] == null) {
        _roomCode = code;
        _isHost = true;
      }
      ack?.call(response);
    });
  }

  void joinGame(String code, {AckHandler? ack}) {
    _emit('join-game', code, (response) {
      if (response['error'] == null) {
        _roomCode = code;
        _isHost = false;
      }
      ack?.call(response);
    });
  }

  void startGame(String code, {AckHandler? ack}) {
    _emit('start-game', code, ack);
  }

  void selectQuestion({
    required String code,
    required int roundIdx,
    required int topicIdx,
    required int scoreIdx,
    AckHandler? ack,
  }) {
    _emit('select-question', {
      'code': code,
      'roundIdx': roundIdx,
      'topicIdx': topicIdx,
      'scoreIdx': scoreIdx,
    }, ack);
  }

  void revealAnswer(String code, {AckHandler? ack}) {
    _emit('reveal-answer', code, ack);
  }

  void revealCatQuestion(String code, {AckHandler? ack}) {
    _emit('reveal-cat-question', code, ack);
  }

  void penalizeTeam({
    required String code,
    required int teamId,
    AckHandler? ack,
  }) {
    _emit('penalize-team', {'code': code, 'teamId': teamId}, ack);
  }

  void assignScore({
    required String code,
    required int teamId,
    AckHandler? ack,
  }) {
    _emit('assign-score', {'code': code, 'teamId': teamId}, ack);
  }

  void skipQuestion(String code, {AckHandler? ack}) {
    _emit('skip-question', code, ack);
  }

  void nextRound({
    required String code,
    required int roundIdx,
    AckHandler? ack,
  }) {
    _emit('next-round', {'code': code, 'roundIdx': roundIdx}, ack);
  }

  void endGame(String code, {AckHandler? ack}) {
    _emit('end-game', code, ack);
  }

  void getState(String code, {AckHandler? ack}) {
    _emit('get-state', code, ack);
  }
}
