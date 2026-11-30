import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/model/api_parse.dart';
import '../core/model/models.dart';
import '../core/sync/sync_repository.dart';
import '../core/system/native_notify.dart';
import '../core/ws/chat_socket.dart';
import 'browser_controller.dart';
import 'workspace_controller.dart';

class ToolCall {
  const ToolCall({
    required this.name,
    this.detail,
    this.display,
    this.running = true,
    this.startedAt = 0,
    this.finishedAt,
    this.failed = false,
  });

  final String name;
  final String? detail;
  final String? display;
  final bool running;
  final int startedAt;
  final int? finishedAt;
  final bool failed;

  ToolCall copyWith({
    String? name,
    String? detail,
    String? display,
    bool? running,
    int? startedAt,
    int? finishedAt,
    bool? failed,
  }) =>
      ToolCall(
        name: name ?? this.name,
        detail: detail ?? this.detail,
        display: display ?? this.display,
        running: running ?? this.running,
        startedAt: startedAt ?? this.startedAt,
        finishedAt: finishedAt ?? this.finishedAt,
        failed: failed ?? this.failed,
      );
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.fromUser,
    required this.text,
    this.clientId,
    this.quote,
    this.images = const [],
    this.thinking,
    this.thinkingMs,
    this.tools = const [],
    this.approvalAction,
    this.approvalRisk,
    this.approvalDone = false,
    this.approvalAllowed = false,
    this.atMillis = 0,
  });

  final String id;
  final bool fromUser;
  final String text;
  final String? clientId;
  final String? quote;
  final List<String> images;
  final String? thinking;
  final int? thinkingMs;
  final List<ToolCall> tools;
  final String? approvalAction;
  final String? approvalRisk;
  final bool approvalDone;
  final bool approvalAllowed;
  final int atMillis;

  ChatMessage copyWith({
    String? id,
    bool? fromUser,
    String? text,
    String? clientId,
    String? quote,
    List<String>? images,
    String? thinking,
    int? thinkingMs,
    List<ToolCall>? tools,
    String? approvalAction,
    String? approvalRisk,
    bool? approvalDone,
    bool? approvalAllowed,
    int? atMillis,
  }) =>
      ChatMessage(
        id: id ?? this.id,
        fromUser: fromUser ?? this.fromUser,
        text: text ?? this.text,
        clientId: clientId ?? this.clientId,
        quote: quote ?? this.quote,
        images: images ?? this.images,
        thinking: thinking ?? this.thinking,
        thinkingMs: thinkingMs ?? this.thinkingMs,
        tools: tools ?? this.tools,
        approvalAction: approvalAction ?? this.approvalAction,
        approvalRisk: approvalRisk ?? this.approvalRisk,
        approvalDone: approvalDone ?? this.approvalDone,
        approvalAllowed: approvalAllowed ?? this.approvalAllowed,
        atMillis: atMillis ?? this.atMillis,
      );
}

class QueuedTurn {
  const QueuedTurn({required this.id, required this.text, required this.clientId});

  final String id;
  final String text;
  final String clientId;
}

class ReplyTarget {
  const ReplyTarget({required this.text, required this.fromUser});

  final String text;
  final bool fromUser;
}

class OutgoingAttachment {
  const OutgoingAttachment({
    required this.name,
    required this.mime,
    required this.bytes,
  });

  final String name;
  final String mime;
  final Uint8List bytes;
}

class ChatState {
  const ChatState({
    this.messages = const [],
    this.busy = false,
    this.socketState = SocketState.idle,
    this.threadId,
    this.queued = const [],
    this.replyTo,
    this.pendingApproval,
  });

  final List<ChatMessage> messages;
  final bool busy;
  final SocketState socketState;
  final String? threadId;
  final List<QueuedTurn> queued;
  final ReplyTarget? replyTo;
  final Approval? pendingApproval;

  bool get hasThread => threadId != null;

  ChatState copyWith({
    List<ChatMessage>? messages,
    bool? busy,
    SocketState? socketState,
    String? threadId,
    bool clearThread = false,
    List<QueuedTurn>? queued,
    ReplyTarget? replyTo,
    bool clearReply = false,
    Approval? pendingApproval,
    bool clearApproval = false,
  }) =>
      ChatState(
        messages: messages ?? this.messages,
        busy: busy ?? this.busy,
        socketState: socketState ?? this.socketState,
        threadId: clearThread ? null : (threadId ?? this.threadId),
        queued: queued ?? this.queued,
        replyTo: clearReply ? null : (replyTo ?? this.replyTo),
        pendingApproval:
            clearApproval ? null : (pendingApproval ?? this.pendingApproval),
      );
}

final chatProvider = NotifierProvider<ChatController, ChatState>(
  ChatController.new,
);

class ChatController extends Notifier<ChatState> {
  final SyncRepository _repo = SyncRepository();
  ChatSocket? _socket;
  int _turnStartedAt = 0;
  int _thinkingStartedAt = 0;
  int _browserRunning = 0;
  Timer? _browserShowTimer;
  Timer? _browserHideTimer;

  String get _agentId => ref.read(workspaceProvider).activeAgentId;

  @override
  ChatState build() {
    ref.listen<String>(
      workspaceProvider.select((s) => s.activeAgentId),
      (previous, next) {
        if (next.isNotEmpty && next != previous) {
          _resetSocket();
          state = const ChatState();
          restoreChat();
        }
      },
    );
    Future.microtask(() {
      if (_agentId.isNotEmpty) restoreChat();
    });
    ref.onDispose(_resetSocket);
    return const ChatState();
  }

  void _resetSocket() {
    _socket?.close();
    _socket = null;
  }

  void connectChat() {
    if (_socket != null) return;
    final agentId = _agentId;
    if (agentId.isEmpty) return;
    final socket = ChatSocket(
      urlProvider: () => _repo.chatWsUrl(agentId),
      onEvent: _handle,
      onState: (s) {
        state = state.copyWith(socketState: s);
        if (s == SocketState.open) {
          final tid = state.threadId;
          if (tid != null) _socket?.subscribe(tid);
        }
      },
      headersProvider: () => _repo.chatWsHeaders(agentId),
    );
    _socket = socket;
    socket.connect();
  }

  Future<void> restoreChat() async {
    if (state.threadId != null) return;
    final agentId = _agentId;
    if (agentId.isEmpty) return;
    final tid = ApiParse.activeThreadId(await _repo.threadsJson(agentId));
    if (tid != null && state.threadId == null) {
      await loadHistory(tid);
    }
  }

  Future<void> loadHistory(String threadId) async {
    final agentId = _agentId;
    if (agentId.isEmpty) return;
    state = state.copyWith(threadId: threadId);
    connectChat();
    _socket?.subscribe(threadId);
    final json = await _repo.historyJson(agentId, threadId);
    if (json == null) {
      state = state.copyWith(
        messages: [
          ChatMessage(
            id: 'err-${DateTime.now().millisecondsSinceEpoch}',
            fromUser: false,
            text:
                '历史没取到：接口没有返回 200。可能是令牌过期，或这条线程不属于「$agentId」。',
          ),
        ],
      );
      return;
    }
    final msgs = ApiParse.history(json);
    final mapped = <ChatMessage>[];
    for (var i = 0; i < msgs.length; i++) {
      final m = msgs[i];
      mapped.add(
        ChatMessage(
          id: 'h-$i',
          fromUser: m.fromUser,
          text: m.text,
          thinking: m.thinking,
          tools: m.tools
              .map(
                (t) => ToolCall(
                  name: t.name,
                  detail: t.detail,
                  running: false,
                  startedAt: 0,
                ),
              )
              .toList(growable: false),
        ),
      );
    }
    state = state.copyWith(
      messages: mapped.isEmpty
          ? [
              ChatMessage(
                id: 'empty-${DateTime.now().millisecondsSinceEpoch}',
                fromUser: false,
                text: '接口返回了空消息（后端投影可能还在生成，过一会儿再进来看看）。',
              ),
            ]
          : mapped,
      pendingApproval: ApiParse.hitlPending(json),
      clearApproval: ApiParse.hitlPending(json) == null,
    );
  }

  /// 新对话：清空本地，再让服务端把 dashboard session 重绑到新线程。
  Future<void> newChat() async {
    state = const ChatState();
    connectChat();
    final agentId = _agentId;
    if (agentId.isEmpty) return;
    final body = await _repo.createThreadJson(agentId);
    if (body == null) return;
    final value = '${jsonDecodeMap(body)?['thread_id'] ?? ''}';
    if (value.isNotEmpty) {
      state = state.copyWith(threadId: value);
    }
  }

  void startReply(String text, bool fromUser) {
    final snippet = text.trim();
    if (snippet.isEmpty) return;
    state = state.copyWith(
      replyTo: ReplyTarget(
        text: snippet.length > 300 ? snippet.substring(0, 300) : snippet,
        fromUser: fromUser,
      ),
    );
  }

  void cancelReply() => state = state.copyWith(clearReply: true);

  void removeQueued(String id) {
    state = state.copyWith(
      queued: state.queued.where((q) => q.id != id).toList(growable: false),
    );
  }

  Future<void> sendMessage(
    String text, [
    List<OutgoingAttachment> attachments = const [],
  ]) async {
    if (text.trim().isEmpty && attachments.isEmpty) return;
    if (attachments.isNotEmpty) {
      if (state.busy) return;
      await _sendWithAttachments(text.trim(), attachments);
      return;
    }
    final trimmed = text.trim();
    if (state.busy) {
      state = state.copyWith(
        queued: [
          ...state.queued,
          QueuedTurn(
            id: 'q-${DateTime.now().millisecondsSinceEpoch}',
            text: trimmed,
            clientId: _newClientId(),
          ),
        ],
      );
      return;
    }
    _startTurn(trimmed);
  }

  Future<void> _sendWithAttachments(
    String text,
    List<OutgoingAttachment> attachments,
  ) async {
    final agentId = _agentId;
    if (agentId.isEmpty) return;
    final blocks = <Map<String, dynamic>>[];
    final urls = <String>[];
    for (final a in attachments) {
      final body = await _repo.uploadChatAttachment(
        agentId,
        a.bytes,
        a.name,
        a.mime,
      );
      final o = body == null ? null : jsonDecodeMap(body);
      if (o == null) continue;
      final path = '${o['workspace_path'] ?? ''}';
      if (path.trim().isEmpty) continue;
      blocks.add(
        <String, dynamic>{
          'type': a.mime.startsWith('image/') ? 'image_url' : 'file',
          'workspace_path': path,
          'media_type': a.mime,
          'filename': a.name,
        },
      );
      final access = '${o['access_url'] ?? ''}';
      if (access.trim().isNotEmpty) urls.add(access);
    }
    if (blocks.isEmpty) {
      _appendAssistant('⚠ 附件没传上去，消息没有发出');
      return;
    }
    final quoted = state.replyTo;
    final shown = text.isEmpty ? '（见附件）' : text;
    final clientId = _newClientId();
    state = state.copyWith(
      messages: [
        ...state.messages,
        ChatMessage(
          id: 'u-${DateTime.now().millisecondsSinceEpoch}',
          fromUser: true,
          text: shown,
          quote: quoted?.text,
          images: urls,
          clientId: clientId,
          atMillis: DateTime.now().millisecondsSinceEpoch,
        ),
        _pendingBubble(),
      ],
      clearReply: true,
    );
    final payload = quoted == null
        ? shown
        : '> ${quoted.text.split('\n').join(' ')}\n\n$shown';
    _dispatchTurn(payload, blocks, clientId);
  }

  void _startTurn(String trimmed, [String? clientId]) {
    final quoted = state.replyTo;
    final id = clientId ?? _newClientId();
    state = state.copyWith(
      messages: [
        ...state.messages,
        ChatMessage(
          id: 'u-${DateTime.now().millisecondsSinceEpoch}',
          fromUser: true,
          text: trimmed,
          quote: quoted?.text,
          clientId: id,
          atMillis: DateTime.now().millisecondsSinceEpoch,
        ),
        _pendingBubble(),
      ],
      clearReply: true,
    );
    final payload = quoted == null
        ? trimmed
        : '> ${quoted.text.split('\n').join(' ')}\n\n$trimmed';
    _dispatchTurn(payload, const [], id);
  }

  void _dispatchTurn(
    String text,
    List<Map<String, dynamic>> attachments,
    String clientId,
  ) {
    state = state.copyWith(busy: true);
    _turnStartedAt = DateTime.now().millisecondsSinceEpoch;
    _thinkingStartedAt = 0;
    connectChat();
    _socket?.sendTurn(
      text,
      threadId: state.threadId,
      attachments: attachments,
      clientMessageId: clientId,
    );
  }

  void stopTurn() {
    _endBrowserTurn();
    _finalizeThinking();
    _dropEmptyTail();
    final tid = state.threadId;
    if (tid != null) _socket?.cancel(tid);
    state = state.copyWith(busy: false);
    _flushQueue();
  }

  Future<void> decide(bool allow) async {
    final threadId = state.threadId;
    if (threadId == null) return;
    final count = state.pendingApproval?.actionCount ?? 1;
    state = state.copyWith(
      messages: state.messages
          .map(
            (m) => m.approvalAction != null && !m.approvalDone
                ? m.copyWith(approvalDone: true, approvalAllowed: allow)
                : m,
          )
          .toList(growable: false),
      clearApproval: true,
    );
    await _repo.decide(_agentId, threadId, allow, null, count);
    state = state.copyWith(busy: true);
    connectChat();
  }

  void retryLastTurn() {
    ChatMessage? last;
    for (final m in state.messages.reversed) {
      if (m.fromUser) {
        last = m;
        break;
      }
    }
    if (last == null || state.busy) return;
    final text = last.text.trim();
    if (text.isEmpty) return;
    var list = state.messages;
    while (list.isNotEmpty && !list.last.fromUser) {
      list = list.sublist(0, list.length - 1);
    }
    state = state.copyWith(messages: [...list, _pendingBubble()]);
    _dispatchTurn(text, const [], last.clientId ?? _newClientId());
  }

  void _flushQueue() {
    if (state.busy) return;
    if (state.queued.isEmpty) return;
    final head = state.queued.first;
    state = state.copyWith(
      queued: state.queued.skip(1).toList(growable: false),
    );
    _startTurn(head.text, head.clientId);
  }

  void _handle(ChatEvent event) {
    switch (event) {
      case ChatText():
        _appendAssistant(event.text);
      case ChatThinking():
        _appendThinking(event.text);
      case ChatTool():
        _upsertTool(event);
      case ChatApproval():
        _dropEmptyTail();
        state = state.copyWith(
          messages: [
            ...state.messages,
            ChatMessage(
              id: 'ap-${DateTime.now().millisecondsSinceEpoch}',
              fromUser: false,
              text: '',
              approvalAction:
                  event.action.isEmpty ? '一步敏感操作' : event.action,
              approvalRisk: event.risk,
              atMillis: DateTime.now().millisecondsSinceEpoch,
            ),
          ],
          busy: false,
          pendingApproval: Approval(
            id: 'pending',
            action: event.action,
            reason: '',
            risk: _riskOf(event.risk),
          ),
        );
        ref.read(workspaceProvider.notifier).refresh();
      case ChatTurnStatus():
        if (event.active) {
          state = state.copyWith(busy: true);
        } else if (state.busy) {
          _finalizeThinking();
          _dropEmptyTail();
          state = state.copyWith(busy: false);
          ref.read(workspaceProvider.notifier).refresh();
          _flushQueue();
        }
      case ChatBound():
        if (state.threadId != event.threadId) {
          state = state.copyWith(threadId: event.threadId);
          if (state.messages.isNotEmpty) {
            ref.read(workspaceProvider.notifier).refresh();
          }
        }
      case ChatDone():
        _endBrowserTurn();
        _finalizeThinking();
        _dropEmptyTail();
        state = state.copyWith(busy: false);
        ref.read(workspaceProvider.notifier).refresh();
        _notifyIfBackground();
        _flushQueue();
      case ChatFailure():
        _endBrowserTurn();
        _finalizeThinking();
        _appendAssistant('⚠ ${event.message}');
        state = state.copyWith(busy: false);
        _notifyFailure(event.message);
      case ChatRaw():
        break;
    }
  }

  RiskLevel _riskOf(String raw) {
    switch (raw.toLowerCase()) {
      case 'low':
      case '低':
        return RiskLevel.low;
      case 'high':
      case '高':
        return RiskLevel.high;
      default:
        return RiskLevel.medium;
    }
  }

  void _appendThinking(String delta) {
    if (delta.trim().isEmpty) return;
    if (_thinkingStartedAt == 0) {
      _thinkingStartedAt = DateTime.now().millisecondsSinceEpoch;
    }
    final list = state.messages;
    final last = list.isEmpty ? null : list.last;
    final ChatMessage msg;
    if (last != null && !last.fromUser) {
      msg = last.copyWith(thinking: '${last.thinking ?? ''}$delta');
      state = state.copyWith(messages: [...list.take(list.length - 1), msg]);
    } else {
      msg = ChatMessage(
        id: 'a-${DateTime.now().millisecondsSinceEpoch}',
        fromUser: false,
        text: '',
        thinking: delta,
        atMillis: DateTime.now().millisecondsSinceEpoch,
      );
      state = state.copyWith(messages: [...list, msg]);
    }
  }

  void _finalizeThinking() {
    final list = state.messages;
    if (list.isEmpty) return;
    final last = list.last;
    if (last.fromUser ||
        (last.thinking ?? '').trim().isEmpty ||
        last.thinkingMs != null) {
      return;
    }
    final started =
        _thinkingStartedAt > 0 ? _thinkingStartedAt : _turnStartedAt;
    if (started <= 0) return;
    final ms = DateTime.now().millisecondsSinceEpoch - started;
    state = state.copyWith(
      messages: [
        ...list.take(list.length - 1),
        last.copyWith(thinkingMs: ms < 0 ? 0 : ms),
      ],
    );
  }

  void _upsertTool(ChatTool event) {
    _noteBrowserTool(event);
    final list = state.messages;
    final last = list.isEmpty ? null : list.last;
    final ChatMessage msg;
    if (last != null && !last.fromUser) {
      msg = last;
    } else {
      msg = ChatMessage(
        id: 'a-${DateTime.now().millisecondsSinceEpoch}',
        fromUser: false,
        text: '',
        atMillis: DateTime.now().millisecondsSinceEpoch,
      );
    }
    final tools = List<ToolCall>.from(msg.tools);
    if (event.phase == 'result') {
      final idx = tools.indexWhere((t) => t.running);
      if (idx >= 0) {
        tools[idx] = tools[idx].copyWith(
          running: false,
          detail: event.detail ?? tools[idx].detail,
          display: event.display ?? tools[idx].display,
          finishedAt: DateTime.now().millisecondsSinceEpoch,
        );
      } else if (event.name.trim().isNotEmpty) {
        tools.add(
          ToolCall(
            name: event.name,
            detail: event.detail,
            display: event.display,
            running: false,
          ),
        );
      }
    } else {
      tools.add(
        ToolCall(
          name: event.name,
          detail: event.detail,
          display: event.display,
          running: true,
          startedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    }
    final updated = msg.copyWith(tools: tools);
    if (last != null && !last.fromUser) {
      state = state.copyWith(
        messages: [...list.take(list.length - 1), updated],
      );
    } else {
      state = state.copyWith(messages: [...list, updated]);
    }
  }

  void _noteBrowserTool(ChatTool event) {
    final browser = event.name.toLowerCase().contains('browser') ||
        (event.display?.contains('浏览器') ?? false);
    if (!browser) return;
    if (event.phase == 'result') {
      _browserRunning = (_browserRunning - 1).clamp(0, 999);
      return;
    }
    _browserRunning++;
    if (ref.read(browserProvider).visible) return;
    _browserShowTimer?.cancel();
    _browserShowTimer = Timer(const Duration(milliseconds: 600), () {
      if (_browserRunning > 0) {
        ref.read(browserProvider.notifier).show();
      }
    });
  }

  void _endBrowserTurn() {
    _browserShowTimer?.cancel();
    if (!ref.read(browserProvider).visible) return;
    _browserHideTimer?.cancel();
    _browserHideTimer = Timer(const Duration(milliseconds: 900), () {
      ref.read(browserProvider.notifier).hide();
    });
  }

  void _appendAssistant(String delta) {
    if (delta.isEmpty) return;
    final list = state.messages;
    final last = list.isEmpty ? null : list.last;
    if (last != null && !last.fromUser) {
      state = state.copyWith(
        messages: [
          ...list.take(list.length - 1),
          last.copyWith(text: last.text + delta),
        ],
      );
    } else {
      state = state.copyWith(
        messages: [
          ...list,
          ChatMessage(
            id: 'a-${DateTime.now().millisecondsSinceEpoch}',
            fromUser: false,
            text: delta,
            atMillis: DateTime.now().millisecondsSinceEpoch,
          ),
        ],
      );
    }
  }

  ChatMessage _pendingBubble() => ChatMessage(
        id: 'a-pending-${DateTime.now().millisecondsSinceEpoch}',
        fromUser: false,
        text: '',
        atMillis: DateTime.now().millisecondsSinceEpoch,
      );

  void _dropEmptyTail() {
    final list = state.messages;
    if (list.isEmpty) return;
    final last = list.last;
    if (!last.fromUser &&
        last.text.trim().isEmpty &&
        (last.thinking ?? '').trim().isEmpty &&
        last.tools.isEmpty &&
        last.approvalAction == null) {
      state = state.copyWith(messages: list.take(list.length - 1).toList());
    }
  }

  String _newClientId() =>
      'c-${DateTime.now().microsecondsSinceEpoch}-${_agentId.hashCode}';

  void _notifyIfBackground() {
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      return;
    }
    String text = '';
    for (final message in state.messages.reversed) {
      if (!message.fromUser && message.text.trim().isNotEmpty) {
        text = message.text.replaceAll(String.fromCharCode(10), ' ');
        break;
      }
    }
    if (text.isEmpty) return;
    final agent = ref.read(workspaceProvider).activeAgent?.name ?? '生活管家';
    NativeNotify.done(
      '$agent 做完了',
      text.length > 80 ? text.substring(0, 80) : text,
    );
  }

  void _notifyFailure(String message) {
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      return;
    }
    NativeNotify.done(
      '任务没完成',
      message.length > 80 ? message.substring(0, 80) : message,
    );
  }
}

Map<String, dynamic>? jsonDecodeMap(String body) {
  try {
    final value = jsonDecode(body);
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  } catch (_) {
    return null;
  }
}
