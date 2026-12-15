import 'dart:async';
import 'dart:convert';

import 'package:minepro_app/services/api_client.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Broadcasts live WebSocket chat events and auto-reconnects when disconnected.
class ChatSocketService {
  final ApiClient api;
  final StreamController<Map<String, dynamic>> _controller =
      StreamController<Map<String, dynamic>>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _reconnectTimer;
  bool _disposed = false;

  ChatSocketService(this.api);

  Stream<Map<String, dynamic>> get events => _controller.stream;

  void connect() {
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

  void _scheduleReconnect() {
    _sub?.cancel();
    _sub = null;
    _channel = null;
    if (_disposed || !api.isAuthenticated) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 4), connect);
  }

  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    _channel = null;
    _controller.close();
  }
}
