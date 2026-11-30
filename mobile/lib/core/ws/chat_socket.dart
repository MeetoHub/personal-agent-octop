import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../auth/native_auth.dart';

/// 对话流里可能出现的事件。结构对不上的一律降级成 [ChatRaw]，保证不丢数据。
sealed class ChatEvent {
  const ChatEvent();
}

final class ChatText extends ChatEvent {
  const ChatText(this.text);

  final String text;
}

final class ChatThinking extends ChatEvent {
  const ChatThinking(this.text);

  final String text;
}

final class ChatTool extends ChatEvent {
  const ChatTool({
    required this.name,
    this.detail,
    this.phase = 'call',
    this.display,
  });

  final String name;
  final String? detail;
  final String phase;
  final String? display;
}

final class ChatApproval extends ChatEvent {
  const ChatApproval({required this.action, required this.risk});

  final String action;
  final String risk;
}

/// 服务端给这次对话落了 thread_id —— 新会话发第一句之前客户端并不知道自己的 id。
final class ChatBound extends ChatEvent {
  const ChatBound(this.threadId);

  final String threadId;
}

/// 订阅后服务端告诉我们这条线程现在有没有回合在跑（断线重连后用来对齐忙碌态）。
final class ChatTurnStatus extends ChatEvent {
  const ChatTurnStatus({required this.active});

  final bool active;
}

final class ChatDone extends ChatEvent {
  const ChatDone();
}

final class ChatFailure extends ChatEvent {
  const ChatFailure(this.message);

  final String message;
}

final class ChatRaw extends ChatEvent {
  const ChatRaw(this.json);

  final String json;
}

enum SocketState { idle, connecting, open, closed, failed }

/// 一条对话 WS。协议来自 octop/api/routers/chat/ws.py：
///
///   发：{"type":"user_turn","text":"..","thread_id":".."}
///       {"type":"ping"} {"type":"cancel","thread_id":".."} {"type":"subscribe","thread_id":".."}
///   收：{"type":"pong"} / {"type":"error",..} / {"type":"done"} / {"type":"turn_status",..}
///       + harness stream chunks（text / thinking / tool_use / tool_result）
class ChatSocket {
  ChatSocket({
    required this._urlProvider,
    required this._onEvent,
    required this._onState,
    this._headersProvider,
  });

  static const _normalCode = 1000;

  /// OkHttp 的 pingInterval(20s)：协议层心跳。
  static const _pingInterval = Duration(seconds: 20);

  /// OkHttp 默认连接超时；IOWebSocketChannel 不传就永远不超时。
  static const _connectTimeout = Duration(seconds: 10);

  final String Function() _urlProvider;
  final void Function(ChatEvent) _onEvent;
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

  // ── 帧解析状态 ──────────────────────────────────────────────
  //
  // 服务端会给每一帧盖上 thread_id（ws_hub.stamp_thread_id）。把「帧里有 id」
  // 当成「绑定到新线程」，就会每个 token 触发一次工作区刷新，界面一直闪。
  String? _lastThreadId;

  // tool_call_chunk 的 name/args 是分片流过来的：按 index 攒齐再开卡片。
  final Map<int, String> _toolNames = <int, String>{};
  final Set<int> _toolStarted = <int>{};

  Future<void> connect() async {
    if (_socket != null || _connecting) return;
    _closedByUs = false;
    _connecting = true;
    _onState(SocketState.connecting);

    try {
      // 每次连接/重连都重新生成 timestamp 与 nonce；签名失败就不连，绝不降级明文。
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
          if (data is String) _onEvent(_parse(data));
        },
        onError: (Object error, StackTrace stackTrace) {
          _handleFailure(channel, error);
        },
        onDone: () {
          if (!identical(_socket, channel)) return;
          _teardown();
          _onState(SocketState.closed);
          // 4001 = token 失效，不重连，交给 UI 跳登录。
          if (!_closedByUs && channel.closeCode != 4001) {
            _scheduleReconnect();
          }
        },
        cancelOnError: false,
      );
    } on DeviceKeyUnavailable catch (e) {
      final message =
          '设备密钥不可用，无法安全连接：${e.message.isEmpty ? '请重新激活设备' : e.message}';
      _onEvent(ChatFailure(message));
      _onState(SocketState.failed);
    } catch (e) {
      _onEvent(ChatFailure('无法建立连接：$e'));
      _onState(SocketState.failed);
    } finally {
      _connecting = false;
    }
  }

  /// 发一句话。threadId 为空时本体自己开新线程。
  void sendTurn(
    String text, {
    String? threadId,
    String? model,
    List<Map<String, dynamic>> attachments = const <Map<String, dynamic>>[],
    String? clientMessageId,
  }) {
    final payload = <String, dynamic>{'type': 'user_turn', 'text': text};
    if (threadId != null && threadId.trim().isNotEmpty) {
      payload['thread_id'] = threadId;
    }
    if (model != null && model.trim().isNotEmpty) {
      payload['model'] = model;
    }
    if (clientMessageId != null && clientMessageId.trim().isNotEmpty) {
      payload['client_message_id'] = clientMessageId;
    }
    // 附件以内容块提交：后端从 messages 里读 inbound/ 的 workspace_path。
    if (attachments.isNotEmpty) {
      final content = <Map<String, dynamic>>[
        ...attachments.map((e) => Map<String, dynamic>.from(e)),
        <String, dynamic>{'type': 'text', 'text': text},
      ];
      payload['messages'] = <Map<String, dynamic>>[
        <String, dynamic>{'role': 'user', 'content': content},
      ];
    }
    if (!_send(jsonEncode(payload))) {
      _onEvent(const ChatFailure('连接已断开，消息没发出去'));
    }
  }

  void cancel(String threadId) {
    _send(
      jsonEncode(<String, dynamic>{'type': 'cancel', 'thread_id': threadId}),
    );
  }

  void subscribe(String threadId) {
    _send(
      jsonEncode(<String, dynamic>{'type': 'subscribe', 'thread_id': threadId}),
    );
  }

  void close() {
    _closedByUs = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    _teardown();
    _lastThreadId = null;
    _toolNames.clear();
    _toolStarted.clear();
    _onState(SocketState.closed);
  }

  bool _send(String text) {
    final socket = _socket;
    if (socket == null) return false;
    try {
      socket.sink.add(text);
      return true;
    } catch (_) {
      return false;
    }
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

  // ── 帧解析：字段名对不上就退回 Raw，不猜 ────────────────────

  ChatEvent _parse(String raw) {
    if (raw.trim().isEmpty) return ChatRaw(raw);

    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return ChatRaw(raw);
    }
    if (decoded is! Map<String, dynamic>) return ChatRaw(raw);
    final o = decoded;

    var tid = _nonNullString(_optString(o, 'thread_id'));
    if (tid == null) {
      final turn = _optMap(o, 'turn');
      if (turn != null) {
        tid = _nonNullString(_optString(turn, 'thread_id'));
      }
    }
    if (tid != null && tid != _lastThreadId) {
      _lastThreadId = tid;
      _onEvent(ChatBound(tid));
    }

    final type = _optString(o, 'type');

    switch (type) {
      case 'pong':
      case '':
        return ChatRaw(raw);

      case 'done':
      case 'turn.ended':
        _toolNames.clear();
        _toolStarted.clear();
        return const ChatDone();

      // 回合状态/抢占（steer）帧：只描述状态，不是内容。
      case 'turn.started':
      case 'turn.resumed':
      case 'turn.busy':
      case 'steer.ack':
      case 'steer.queued':
      case 'steer.rejected':
      case 'steer.discarded':
      case 'steer.drained':
      case 'thread_title':
      case 'slash_action':
        return ChatRaw(raw);

      // 订阅回执：active=false 说明这条线程已经空闲（用来收尾断线时漏掉的 done）。
      case 'turn_status':
        return ChatTurnStatus(active: _optBool(o, 'active'));

      // 服务端把用户这句话回显给所有订阅者。本机已经乐观插入过；
      // 再当助手文本追加，就会出现「我说的话又冒出一个气泡」。
      case 'user':
      case 'user_message':
      case 'user_turn':
        return ChatRaw(raw);

      case 'error':
        final message = _optString(o, 'message');
        return ChatFailure(message.trim().isEmpty ? '出错了' : message);

      case 'thinking':
      case 'reasoning':
        final t = _firstNonBlank(o, const [
          'thinking',
          'text',
          'delta',
          'content',
        ]);
        return t.trim().isEmpty ? ChatRaw(raw) : ChatThinking(t);

      // 本体原始分片：name 可能只来一次，args 逐片到；流关里名字和参数都齐了才开卡片。
      case 'tool_call_chunk':
        final idx = _optInt(o, 'index');
        final frag = _optString(o, 'name');
        if (frag.trim().isNotEmpty && frag != 'null') {
          _toolNames[idx] = (_toolNames[idx] ?? '') + frag;
        }
        final label = _toolNames[idx] ?? '';
        // 名字一到就登记（不等 args）：有些工具没有参数，等 args 会漏掉整个调用。
        if (label.trim().isNotEmpty && !_toolStarted.contains(idx)) {
          _toolStarted.add(idx);
          final args = _optString(o, 'args');
          final display = _firstNonBlank(o, const ['display_name']);
          return ChatTool(
            name: label,
            detail: args.trim().isNotEmpty ? args : null,
            display: display.trim().isNotEmpty ? display : null,
          );
        }
        return ChatRaw(raw);

      case 'tool_use':
      case 'tool_call':
      case 'tool_start':
        final display = _firstNonBlank(o, const ['display_name']);
        return ChatTool(
          name: _firstNonBlank(o, const ['name', 'tool', 'tool_name']),
          detail: _toolDetail(o),
          phase: 'call',
          display: display.trim().isNotEmpty ? display : null,
        );

      case 'tool_result':
      case 'tool_end':
        final display = _firstNonBlank(o, const ['display_name']);
        return ChatTool(
          name: _firstNonBlank(o, const ['name', 'tool', 'tool_name']),
          detail: _firstNonBlank(o, const ['output', 'content', 'result']),
          phase: 'result',
          display: display.trim().isNotEmpty ? display : null,
        );

      case 'hitl_required':
        return _approvalOf(o) ?? ChatRaw(raw);

      case 'approval':
      case 'hitl':
      case 'hitl_request':
        final action = _firstNonBlank(o, const [
          'action',
          'title',
          'message',
          'text',
        ]);
        final risk = _optString(o, 'risk');
        return ChatApproval(
          action: action.trim().isEmpty ? '一步敏感操作' : action,
          risk: risk.trim().isEmpty ? 'medium' : risk,
        );

      case 'token':
      case 'text':
      case 'delta':
      case 'text_delta':
      case 'chunk':
      case 'content_block_delta':
        final t = _firstNonBlank(o, const ['text', 'delta', 'content']);
        return t.trim().isEmpty ? ChatRaw(raw) : ChatText(t);

      // 未知帧一律忽略。以前会从任意帧里抓 text/content，
      // 服务端一加新帧（比如 user 回显）就会串进对话。
      default:
        return ChatRaw(raw);
    }
  }

  String? _toolDetail(Map<String, dynamic> o) {
    final input = o['input'];
    if (input is Map || input is List) return jsonEncode(input);
    final text = _optString(o, 'input');
    return text.trim().isNotEmpty ? text : null;
  }

  /// hitl_required：{"request":{"action_requests":[{"name","args","description"}]}}
  ChatApproval? _approvalOf(Map<String, dynamic> o) {
    final req = _optMap(o, 'request');
    if (req == null) return null;
    final actions = _optList(req, 'action_requests');
    if (actions == null || actions.isEmpty) return null;
    final first = actions.first;
    if (first is! Map) return null;
    final action = Map<String, dynamic>.from(first);
    final name = _nonNullString(_optString(action, 'name'));
    final desc = _nonNullString(_optString(action, 'description'));
    final extra = actions.length > 1 ? ' 等 ${actions.length} 项' : '';
    final risk = _nonNullString(_optString(req, 'risk')) ?? 'medium';
    return ChatApproval(action: (desc ?? name ?? '一步敏感操作') + extra, risk: risk);
  }

  String _firstNonBlank(Map<String, dynamic> o, List<String> keys) {
    for (final key in keys) {
      final value = _optString(o, key);
      if (value.trim().isNotEmpty && value != 'null') return value;
    }
    return '';
  }

  String? _nonNullString(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || value == 'null') return null;
    return value;
  }

  String _optString(Map<String, dynamic> o, String key) {
    final value = o[key];
    if (value == null) return '';
    if (value is String) return value;
    if (value is Map || value is List) return jsonEncode(value);
    return value.toString();
  }

  bool _optBool(Map<String, dynamic> o, String key, [bool fallback = false]) {
    final value = o[key];
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final text = value.toLowerCase();
      if (text == 'true') return true;
      if (text == 'false') return false;
    }
    return fallback;
  }

  int _optInt(Map<String, dynamic> o, String key, [int fallback = 0]) {
    final value = o[key];
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }

  Map<String, dynamic>? _optMap(Map<String, dynamic> o, String key) {
    final value = o[key];
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  List<dynamic>? _optList(Map<String, dynamic> o, String key) {
    final value = o[key];
    return value is List ? value : null;
  }
}
