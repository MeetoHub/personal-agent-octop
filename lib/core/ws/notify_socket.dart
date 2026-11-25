import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../auth/native_auth.dart';
import 'chat_socket.dart' show SocketState;

/// 服务端主动推送的一条消息（定时简报、主动关怀、工单提醒等）。
class PushEvent {
  const PushEvent({
    required this.threadId,
    required this.text,
    required this.agentId,
    required this.agentName,
    this.kind,
    this.ticketId,
    this.deepLink,
  });

  final String? threadId;
  final String text;
  final String agentId;
  final String agentName;
  final String? kind;
  final String? ticketId;
  final String? deepLink;
}

/// `/api/notifications/ws` 的轻量客户端。
///
/// 这条 WS 只负责“有新东西”的提醒，不承载对话流；收到 dashboard_push 后
/// 由 App 层刷新线程并给用户一个入口。
class NotifySocket {
  NotifySocket({
    required this._urlProvider,
    required this._onPush,
    required this._onState,
    this._headersProvider,
  });

  static const _normalCode = 1000;

  /// OkHttp 的 pingInterval(20s)：协议层心跳。
  static const _pingInterval = Duration(seconds: 20);

  /// OkHttp 默认连接超时；IOWebSocketChannel 不传就永远不超时。
  static const _connectTimeout = Duration(seconds: 10);

  final String Function() _urlProvider;
  final void Function(PushEvent) _onPush;
  final void Function(SocketState) _onState;

  /// WS 握手头：Authorization +（app_key 时）PoP；抛异常表示不能安全连接。
  final Future<Map<String, String>> Function()? _headersProvider;

  WebSocketChannel? _socket;
  Timer? _heartbeat;
  Timer? _retryTimer;
  bool _connecting = false;
  int _attempt = 0;
  bool _closedByUs = false;

  bool get isOpen => _socket != null;

  Future<void> connect() async {
    if (_socket != null || _connecting) return;
    _closedByUs = false;
    _connecting = true;
    _onState(SocketState.connecting);

    try {
      final url = _urlProvider();
      final headers =
          await _headersProvider?.call() ?? const <String, String>{};
      if (_closedByUs) return;

      final channel = IOWebSocketChannel.connect(
        Uri.parse(url),
        headers: headers,
        pingInterval: _pingInterval,
        connectTimeout: _connectTimeout,
      );
      _socket = channel;

      channel.ready.then(
        (_) {
          if (!identical(_socket, channel)) return;
          _attempt = 0;
          _onState(SocketState.open);
          _heartbeat?.cancel();
          _heartbeat = Timer.periodic(const Duration(seconds: 25), (_) {
            if (!identical(_socket, channel)) return;
            try {
              channel.sink.add('{"type":"ping"}');
            } catch (_) {
              // 与 Kotlin 的 runCatching 一致：心跳发不出去不影响后续重连。
            }
          });
        },
        onError: (Object error) {
          _handleFailure(channel, error);
        },
      );

      channel.stream.listen(
        (dynamic data) {
          if (!identical(_socket, channel)) return;
          if (data is String) _handleMessage(data);
        },
        onError: (Object error, StackTrace stackTrace) {
          _handleFailure(channel, error);
        },
        onDone: () {
          if (!identical(_socket, channel)) return;
          _teardown();
          _onState(SocketState.closed);
          if (!_closedByUs && channel.closeCode != 4001) {
            _scheduleReconnect();
          }
        },
        cancelOnError: false,
      );
    } on DeviceKeyUnavailable {
      _onState(SocketState.failed);
    } catch (_) {
      _onState(SocketState.failed);
    } finally {
      _connecting = false;
    }
  }

  void _handleMessage(String raw) {
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return;
    }
    if (decoded is! Map<String, dynamic>) return;
    final o = decoded;
    if (_optString(o, 'type') != 'dashboard_push') return;

    final threadId = _nonNullString(_optString(o, 'thread_id'));
    final ticketId = _nonNullString(_optString(o, 'ticket_id'));
    final body = _optString(o, 'text').trim();
    if (body.isEmpty) return;
    if (threadId == null && ticketId == null) return;

    final rawName = _optString(o, 'agent_name');
    final name = rawName.trim().isEmpty ? '生活管家' : rawName;
    _onPush(
      PushEvent(
        threadId: threadId,
        text: body,
        agentId: _optString(o, 'agent_id'),
        agentName: name,
        kind: _nonNullString(_optString(o, 'kind')),
        ticketId: ticketId,
        deepLink: _nonNullString(_optString(o, 'deep_link')),
      ),
    );
  }

  void close() {
    _closedByUs = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    _teardown();
    _onState(SocketState.closed);
  }

  void _handleFailure(WebSocketChannel channel, Object error) {
    if (!identical(_socket, channel)) return;
    _teardown();
    _onState(SocketState.failed);
    if (!_closedByUs) _scheduleReconnect();
  }

  void _teardown() {
    _heartbeat?.cancel();
    _heartbeat = null;
    final socket = _socket;
    _socket = null;
    if (socket != null) {
      try {
        socket.sink.close(_normalCode);
      } catch (_) {
        // 已经断开时 close 会抛，忽略即可。
      }
    }
  }

  void _scheduleReconnect() {
    _retryTimer?.cancel();
    _attempt++;
    final shift = _attempt > 4 ? 4 : _attempt;
    final waitMs = (1000 << shift).clamp(0, 30000);
    _retryTimer = Timer(Duration(milliseconds: waitMs), () {
      if (!_closedByUs) connect();
    });
  }

  String _optString(Map<String, dynamic> o, String key) {
    final value = o[key];
    if (value == null) return '';
    if (value is String) return value;
    if (value is Map || value is List) return jsonEncode(value);
    return value.toString();
  }

  String? _nonNullString(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || value == 'null') return null;
    return value;
  }
}
