import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Broadcasts live WebSocket chat, presence, and typing events with auto-reconnect.
class ChatSocketService {
  final ApiClient api;
  final StreamController<Map<String, dynamic>> _controller =
      StreamController<Map<String, dynamic>>.broadcast();
  final ValueNotifier<Set<String>> onlineUserIds =
      ValueNotifier<Set<String>>(<String>{});

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _reconnectTimer;
  bool _disposed = false;
  bool _paused = false;

  ChatSocketService(this.api);

  Stream<Map<String, dynamic>> get events => _controller.stream;

  bool isOnline(String userId) => onlineUserIds.value.contains(userId);

  void syncOnlineUsers(Iterable<String> ids) {
    final next = Set<String>.from(ids);
    if (!setEquals(onlineUserIds.value, next)) {
      onlineUserIds.value = next;
    }
  }

  void _setOnline(String userId, bool online) {
    if (userId.isEmpty) return;
    final current = onlineUserIds.value;
    if (online && !current.contains(userId)) {
      onlineUserIds.value = {...current, userId};
    } else if (!online && current.contains(userId)) {
      final next = Set<String>.from(current)..remove(userId);
      onlineUserIds.value = next;
    }
  }

  void connect() {
    _paused = false;
    if (_disposed || _channel != null) return;
    final uri = api.webSocketUri;
    if (uri == null) return;

    try {
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;
      _sub = channel.stream.listen(
        (raw) {
          if (raw is String && raw.isNotEmpty) {
            try {
              final parsed = jsonDecode(raw) as Map<String, dynamic>;
              if (parsed['type'] == 'presence') {
                final uid = (parsed['user_id'] ?? '').toString();
                _setOnline(uid, parsed['is_online'] == true);
              }
              if (!_controller.isClosed) {
                _controller.add(parsed);
              }
            } catch (_) {}
          }
        },
        onError: (_) => _scheduleReconnect(),
        onDone: _scheduleReconnect,
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  /// Closes the socket while the app is backgrounded so presence flips offline immediately.
  void disconnect() {
    _paused = true;
    _reconnectTimer?.cancel();
    _sub?.cancel();
    _sub = null;
    _channel?.sink.close();
    _channel = null;
  }

  /// Sends a lightweight JSON event (e.g. typing indicator) over the active WebSocket.
  void send(Map<String, dynamic> payload) {
    final ch = _channel;
    if (_disposed || ch == null) return;
    try {
      ch.sink.add(jsonEncode(payload));
    } catch (_) {}
  }

  void _scheduleReconnect() {
    _sub?.cancel();
    _sub = null;
    _channel = null;
    if (_disposed || _paused || !api.isAuthenticated) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 4), connect);
  }

  void dispose() {
    _disposed = true;
    _paused = true;
    _reconnectTimer?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    _channel = null;
    onlineUserIds.dispose();
    _controller.close();
  }
}
