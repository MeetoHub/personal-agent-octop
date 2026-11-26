import 'dart:async';
import 'dart:math' as math;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/model/api_parse.dart';
import '../../core/model/models.dart';
import '../../core/sync/sync_repository.dart';
import '../../core/theme/octop_theme.dart';
import '../../core/theme/octop_tokens.dart';
import '../../core/ws/chat_socket.dart';
import '../../state/app_events.dart';
import '../../state/brief_controller.dart';
import '../../state/browser_controller.dart';
import '../../state/chat_controller.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/expert_avatar.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/octop_icons.dart';
import '../../widgets/markdown/octop_markdown.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<OutgoingAttachment> _pending = [];
  List<RelationItem> _relations = const [];
  bool _follow = true;
  int _lastTail = -1;
  int _lastCount = -1;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadRelations();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final events = ref.read(appEventsProvider);
      if (events.hasShare) _applyShare(events);
    });
  }

  Future<void> _loadRelations() async {
    final raw = await SyncRepository().relationsJson();
    if (!mounted) return;
    setState(() => _relations = ApiParse.relations(raw));
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final max = _scroll.position.maxScrollExtent;
    final atBottom = max - _scroll.position.pixels <= 80;
    if (atBottom && !_follow) setState(() => _follow = true);
    if (!atBottom && _follow && _scroll.position.userScrollDirection ==
        ScrollDirection.reverse) {
      setState(() => _follow = false);
    }
  }

  void _scheduleFollow(ChatState chat) {
    final last = chat.messages.isEmpty ? null : chat.messages.last;
    final tail = last == null
        ? 0
        : last.text.length * 31 +
            (last.thinking?.length ?? 0) * 7 +
            last.tools.length;
    if (!_follow ||
        (chat.messages.length == _lastCount && tail == _lastTail)) {
      return;
    }
    _lastTail = tail;
    _lastCount = chat.messages.length;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || !_follow) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _pickFiles() async {
    final files = await FilePicker.pickFiles(type: FileType.any);
    if (files.isEmpty) return;
    final additions = <OutgoingAttachment>[];
    for (final file in files) {
      Uint8List bytes;
      try {
        bytes = await file.readAsBytes();
      } catch (_) {
        continue;
      }
      if (bytes.isEmpty) continue;
      additions.add(
        OutgoingAttachment(
          name: file.name,
          mime: _mimeOf(file.name),
          bytes: bytes,
        ),
      );
    }
    if (!mounted || additions.isEmpty) return;
    setState(() => _pending.addAll(additions));
  }

  String _mimeOf(String name) {
    final ext = name.split('.').last.toLowerCase();
    return switch (ext) {
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      'pdf' => 'application/pdf',
      'txt' || 'md' || 'json' || 'csv' => 'text/plain',
      _ => 'application/octet-stream',
    };
  }

  Future<void> _applyShare(AppEventsState events) async {
    final additions = <OutgoingAttachment>[];
    for (final path in events.paths) {
      try {
        final file = File(path);
        final bytes = await file.readAsBytes();
        final name = path.split(Platform.pathSeparator).last;
        additions.add(
          OutgoingAttachment(
            name: name,
            mime: _mimeOf(name),
            bytes: bytes,
          ),
        );
      } catch (_) {
        // 分享缓存文件读不到就跳过
      }
    }
    if (!mounted) return;
    setState(() {
      if (additions.isNotEmpty) _pending.addAll(additions);
      if (events.text.isNotEmpty) _input.text = events.text;
    });
    ref.read(appEventsProvider.notifier).consumeShare();
  }

  void _send() {
    final text = _input.text;
    if (text.trim().isEmpty && _pending.isEmpty) return;
    final controller = ref.read(chatProvider.notifier);
    final attachments = List<OutgoingAttachment>.from(_pending);
    _input.clear();
    setState(() {
      _pending.clear();
      _follow = true;
    });
    controller.sendMessage(text, attachments);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    ref.listen(appEventsProvider, (previous, next) {
      if (next.hasShare) _applyShare(next);
    });
    final workspace = ref.watch(workspaceProvider);
    final chat = ref.watch(chatProvider);
    final controller = ref.read(chatProvider.notifier);
    final agent = workspace.activeAgent;
    final workers = workspace.experts
        .where(
          (e) =>
              !e.isRootAgent &&
              !e.isArchived &&
              agent != null &&
              (e.parentAgentId == agent.id ||
                  e.createdByAgentId == agent.id),
        )
        .toList(growable: false);
    _scheduleFollow(chat);

    final topInset = MediaQuery.paddingOf(context).top;
    final showStatus = chat.busy || chat.socketState != SocketState.open;
    final headerSpace = topInset +
        152 +
        (workers.isNotEmpty ? 28 : 0) +
        (showStatus ? 19 : 0);

    return Stack(
      children: [
        Positioned.fill(
          child: chat.messages.isEmpty
              ? _Welcome(
                  agent: agent,
                  relations: _relations,
                  topPadding: headerSpace,
                  onPrompt: (text) {
                    setState(() => _follow = true);
                    controller.sendMessage(text);
                  },
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: EdgeInsets.only(
                    top: headerSpace,
                    bottom: 132,
                    left: 0,
                    right: 0,
                  ),
                  itemCount: chat.messages.length,
                  itemBuilder: (context, index) {
                    final m = chat.messages[index];
                    final isLast = index == chat.messages.length - 1;
                    return Padding(
                      padding: EdgeInsets.only(
                        top: index == 0 ? 0 : 10,
                        left: 18,
                        right: 18,
                      ),
                      child: _MessageView(
                        message: m,
                        isLast: isLast,
                        busy: chat.busy,
                        onDecide: controller.decide,
                        onRegenerate: controller.retryLastTurn,
                        onReply: () =>
                            controller.startReply(m.text, m.fromUser),
                        onOpenBrief: (brief) {
                          ref.read(briefProvider.notifier).open(brief);
                          context.push('/brief');
                        },
                      ),
                    );
                  },
                ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: _ChatHeader(
            agent: agent,
            workers: workers,
            subtitle: _statusText(chat),
            statusColor: _statusColor(chat, c),
            showStatus: showStatus,
            onSettings: () => context.push('/settings'),
            onAgent: agent == null
                ? null
                : () => context.push('/expert/${agent.id}'),
            onWorker: (id) => context.push('/expert/$id'),
            onTeam: () => context.push('/experts'),
            onNewChat: () {
              _input.clear();
              setState(() {
                _pending.clear();
                _follow = true;
              });
              controller.newChat();
            },
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _ComposerArea(
            input: _input,
            busy: chat.busy,
            queued: chat.queued,
            pending: _pending,
            reply: chat.replyTo,
            onRemoveQueued: controller.removeQueued,
            onCancelReply: controller.cancelReply,
            onRemovePending: (index) => setState(() => _pending.removeAt(index)),
            onPick: _pickFiles,
            onSend: _send,
            onStop: controller.stopTurn,
          ),
        ),
        if (!_follow && chat.messages.isNotEmpty)
          Positioned(
            right: 18,
            bottom: 140,
            child: Pressable(
              onTap: () {
                setState(() => _follow = true);
                if (_scroll.hasClients) {
                  _scroll.jumpTo(_scroll.position.maxScrollExtent);
                }
              },
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: c.bgElevated.withValues(alpha: 0.9),
                  shape: BoxShape.circle,
                  border: Border.all(color: c.borderPrimary),
                ),
                child: Transform.rotate(
                  angle: 1.5708,
                  child: OctopIcon('chevron-right', size: 18, color: c.textSecondary),
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _statusText(ChatState chat) {
    final runningTool = _runningTool(chat.messages);
    if (chat.busy && runningTool != null) {
      return '正在使用：${runningTool.name}';
    }
    if (chat.busy) return '思考中…';
    return switch (chat.socketState) {
      SocketState.open => '已连上本体',
      SocketState.connecting => '连接中…',
      SocketState.failed => '断线，正在重试',
      SocketState.closed => '已断开',
      SocketState.idle => '未连接',
    };
  }

  ToolCall? _runningTool(List<ChatMessage> messages) {
    for (final m in messages.reversed) {
      if (m.fromUser) continue;
      for (final t in m.tools.reversed) {
        if (t.running) return t;
      }
    }
    return null;
  }

  Color _statusColor(ChatState chat, OctopColors c) {
    if (chat.busy) {
      return _runningTool(chat.messages) != null ? c.warningText : c.brand;
    }
    return switch (chat.socketState) {
      SocketState.open => c.success,
      SocketState.connecting => c.warningText,
      SocketState.failed => c.danger,
      _ => c.textTertiary,
    };
  }
}

class _ChatHeader extends StatelessWidget {
  const _ChatHeader({
    required this.agent,
    required this.workers,
    required this.subtitle,
    required this.statusColor,
    required this.showStatus,
    required this.onSettings,
    required this.onAgent,
    required this.onWorker,
    required this.onTeam,
    required this.onNewChat,
  });

  final Expert? agent;
  final List<Expert> workers;
  final String subtitle;
  final Color statusColor;
  final bool showStatus;
  final VoidCallback onSettings;
  final VoidCallback? onAgent;
  final ValueChanged<String> onWorker;
  final VoidCallback onTeam;
  final VoidCallback onNewChat;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final top = MediaQuery.paddingOf(context).top;
    final height = top +
        152 +
        (workers.isNotEmpty ? 28 : 0) +
        (showStatus ? 19 : 0);
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          height: height,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                c.bgPage.withValues(alpha: 0.78),
                c.bgPage.withValues(alpha: 0.45),
                c.bgPage.withValues(alpha: 0),
              ],
              stops: const [0, 0.62, 1],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                left: 18,
                right: 18,
                top: top + 6,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _HeaderCircle(
                      onTap: onSettings,
                      child: TabIcon(
                        TabGlyph.settings,
                        color: c.textPrimary,
                        size: 19,
                      ),
                    ),
                    _HeaderCircle(
                      onTap: onNewChat,
                      child: OctopIcon(
                        'pencil',
                        size: 18,
                        color: c.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                top: top + 4,
                left: 0,
                right: 0,
                child: Column(
                  children: [
                    Pressable(
                      scaleDown: 0.94,
                      onTap: onAgent,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.12),
                              blurRadius: 16,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ExpertAvatar(
                          iconUrl: agent?.iconUrl,
                          iconName: agent?.iconName,
                          accent: agent == null
                              ? c.brand
                              : Color(agent!.color),
                          slot: 64,
                          imageLoader: (url) =>
                              SyncRepository().imageBytes(url),
                        ),
                      ),
                    ),
                    const SizedBox(height: 9),
                    Pressable(
                      scaleDown: 0.96,
                      onTap: onAgent,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: c.bgElevated.withValues(alpha: 0.82),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          agent?.name ?? 'Octop',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    if (workers.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final w in workers.take(5))
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 3),
                              child: Pressable(
                                scaleDown: 0.9,
                                onTap: () => onWorker(w.id),
                                child: ExpertAvatar(
                                  iconUrl: w.iconUrl,
                                  iconName: w.iconName,
                                  accent: Color(w.color),
                                  slot: 22,
                                  imageLoader: (url) =>
                                      SyncRepository().imageBytes(url),
                                ),
                              ),
                            ),
                          if (workers.length > 5)
                            Pressable(
                              onTap: onTeam,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 4,
                                ),
                                child: Text(
                                  '+${workers.length - 5}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: c.textTertiary,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (showStatus) ...[
                      const SizedBox(height: 5),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            subtitle,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 11,
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderCircle extends StatelessWidget {
  const _HeaderCircle({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Pressable(
      scaleDown: 0.92,
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: c.bgElevated.withValues(alpha: 0.88),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.10),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Center(child: child),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({
    required this.agent,
    required this.relations,
    required this.topPadding,
    required this.onPrompt,
  });

  final Expert? agent;
  final List<RelationItem> relations;
  final double topPadding;
  final ValueChanged<String> onPrompt;

  static const _cards = [
    (
      '今天要办什么，帮我理清楚',
      '先做什么、提前准备什么，一眼就清楚',
      '帮我看看今天要办的事，按轻重缓急理一下。',
      TabGlyph.calendar,
    ),
    (
      '不错过你关心的事',
      '重要的进展和变化，不用你亲自去翻',
      '最近有什么跟我有关的重要消息吗？挑要紧的说。',
      TabGlyph.digest,
    ),
    (
      '随手说，我帮你记着',
      '琐事和灵感都记好，随时找得到',
      '帮我记一件事：',
      TabGlyph.note,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final now = DateFormat('HH:mm').format(DateTime.now());
    return SingleChildScrollView(
      padding: EdgeInsets.only(top: topPadding, bottom: 150),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 26),
        child: Column(
          children: [
            Text(
              '今天 $now',
              style: TextStyle(fontSize: 11, color: c.textTertiary),
            ),
            const SizedBox(height: 14),
            _WelcomeBubble('你好，我是${agent?.name ?? '生活管家'}。'),
            const SizedBox(height: 9),
            _WelcomeBubble('家里的事、要办的事、需要你拿主意的事，跟我说一声就行。'),
            const SizedBox(height: 9),
            Glass(
              borderRadius: BorderRadius.circular(24),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 15, 18, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '也可以从一件小事开始：',
                      style: TextStyle(
                        fontSize: 16,
                        height: 27 / 16,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    for (var i = 0; i < _cards.length; i++) ...[
                      if (i > 0)
                        Container(height: 1, color: c.borderSecondary),
                      Pressable(
                        scaleDown: 0.985,
                        onTap: () => onPrompt(_cards[i].$3),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: _tint(c, i),
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                child: Center(
                                  child: TabIcon(
                                    _cards[i].$4,
                                    color: c.textPrimary,
                                    size: 19,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _cards[i].$1,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w500,
                                        color: c.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      _cards[i].$2,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        height: 17 / 12,
                                        color: c.textTertiary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '›',
                                style: TextStyle(
                                  fontSize: 17,
                                  color: c.textTertiary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 9),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                color: c.warningText.withValues(alpha: c.isDark ? 0.14 : 0.12),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '关于你',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.08,
                      color: c.warningText,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    relations.isEmpty
                        ? '在对话里说说你身边的人和事，我会记住。'
                        : relations
                                .take(3)
                                .map(
                                  (e) => e.relation.isEmpty
                                      ? e.person
                                      : '${e.person}（${e.relation}）',
                                )
                                .join(' · ') +
                            (relations.length > 3
                                ? ' 等 ${relations.length} 人'
                                : ''),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 19 / 13,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _tint(OctopColors c, int index) {
    return switch (index % 3) {
      0 => c.success.withValues(alpha: c.isDark ? 0.18 : 0.14),
      1 => c.brand.withValues(alpha: c.isDark ? 0.22 : 0.10),
      _ => c.warningText.withValues(alpha: c.isDark ? 0.20 : 0.16),
    };
  }
}

class _WelcomeBubble extends StatelessWidget {
  const _WelcomeBubble(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: c.assistantBubbleBg,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(22),
            topRight: Radius.circular(22),
            bottomRight: Radius.circular(22),
            bottomLeft: Radius.circular(7),
          ),
          border: Border.all(color: c.assistantBubbleBorder),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 16,
            height: 26 / 16,
            color: c.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _MessageView extends StatelessWidget {
  const _MessageView({
    required this.message,
    required this.isLast,
    required this.busy,
    required this.onDecide,
    required this.onRegenerate,
    required this.onReply,
    required this.onOpenBrief,
  });

  final ChatMessage message;
  final bool isLast;
  final bool busy;
  final ValueChanged<bool> onDecide;
  final VoidCallback onRegenerate;
  final VoidCallback onReply;
  final ValueChanged<BriefRef> onOpenBrief;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    if (!message.fromUser && message.approvalAction != null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ApprovalCard(
            approval: Approval(
              id: message.id,
              action: message.approvalAction!,
              reason: '这一步需要你确认后才会继续。',
              risk: _risk(message.approvalRisk),
            ),
            onApprove: message.approvalDone
                ? () {}
                : () => onDecide(true),
            onDeny: message.approvalDone ? () {} : () => onDecide(false),
          ),
        ),
      );
    }

    if (message.fromUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: _SwipeReply(
          onReply: onReply,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: GestureDetector(
              onLongPress: () {
                Clipboard.setData(ClipboardData(text: message.text));
                HapticFeedback.mediumImpact();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: c.brand.withValues(alpha: c.isDark ? 0.24 : 0.13),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(22),
                    topRight: Radius.circular(22),
                    bottomRight: Radius.circular(7),
                    bottomLeft: Radius.circular(22),
                  ),
                  border: Border.all(
                    color: c.brand.withValues(alpha: 0.22),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (message.quote != null) ...[
                      _QuoteBlock(text: message.quote!),
                      const SizedBox(height: 6),
                    ],
                    for (final url in message.images) ...[
                      _RemoteImage(url: url),
                      const SizedBox(height: 6),
                    ],
                    Text(
                      message.text,
                      style: TextStyle(
                        fontSize: 16,
                        height: 26 / 16,
                        color: c.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final streaming = busy && isLast;
    final hasProcess =
        (message.thinking ?? '').trim().isNotEmpty || message.tools.isNotEmpty;
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.9,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (hasProcess || (streaming && message.text.trim().isEmpty)) ...[
              _ProcessTraceCard(
                thinking: message.thinking,
                thinkingMs: message.thinkingMs,
                tools: message.tools,
                streaming: streaming,
                startedAt: message.atMillis,
              ),
              const SizedBox(height: 6),
            ],
            if (isLast) const _InlineBrowserCard(),
            if (message.text.trim().isNotEmpty)
              _SwipeReply(
                onReply: onReply,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: c.assistantBubbleBg,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(22),
                      topRight: Radius.circular(22),
                      bottomRight: Radius.circular(22),
                      bottomLeft: Radius.circular(7),
                    ),
                    border: Border.all(color: c.assistantBubbleBorder),
                  ),
                  child: OctopMarkdown(
                    text: message.text,
                    streaming: streaming,
                    imageLoader: (url, {required auth}) =>
                        SyncRepository().downloadBytes(url, auth: auth),
                    onOpenUrl: (url) => HapticFeedback.selectionClick(),
                    onOpenBrief: onOpenBrief,
                  ),
                ),
              ),
            if (isLast && !streaming && message.text.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Text(
                    DateFormat('HH:mm').format(
                      DateTime.fromMillisecondsSinceEpoch(
                        message.atMillis > 0
                            ? message.atMillis
                            : DateTime.now().millisecondsSinceEpoch,
                      ),
                    ),
                    style: TextStyle(fontSize: 10, color: c.textTertiary),
                  ),
                  const SizedBox(width: 16),
                  Pressable(
                    onTap: () => Clipboard.setData(
                      ClipboardData(text: message.text),
                    ),
                    child: Text(
                      '复制',
                      style: TextStyle(fontSize: 11, color: c.textSecondary),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Pressable(
                    onTap: onRegenerate,
                    child: Text(
                      '重新生成',
                      style: TextStyle(fontSize: 11, color: c.textSecondary),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  RiskLevel _risk(String? raw) {
    return switch ((raw ?? '').toLowerCase()) {
      'low' || '低' => RiskLevel.low,
      'high' || '高' => RiskLevel.high,
      _ => RiskLevel.medium,
    };
  }
}

class _SwipeReply extends StatefulWidget {
  const _SwipeReply({required this.child, required this.onReply});

  final Widget child;
  final VoidCallback onReply;

  @override
  State<_SwipeReply> createState() => _SwipeReplyState();
}

class _SwipeReplyState extends State<_SwipeReply> {
  double _dx = 0;
  bool _triggered = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragUpdate: (d) {
        if (d.delta.dx <= 0) return;
        setState(() => _dx = (_dx + d.delta.dx).clamp(0, 72));
        if (_dx >= 64 && !_triggered) {
          _triggered = true;
          HapticFeedback.selectionClick();
        }
      },
      onHorizontalDragEnd: (_) {
        if (_dx >= 64) {
          widget.onReply();
        }
        setState(() {
          _dx = 0;
          _triggered = false;
        });
      },
      onHorizontalDragCancel: () {
        setState(() {
          _dx = 0;
          _triggered = false;
        });
      },
      child: Transform.translate(
        offset: Offset(_dx * 0.6, 0),
        child: widget.child,
      ),
    );
  }
}

class _QuoteBlock extends StatelessWidget {
  const _QuoteBlock({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      padding: const EdgeInsets.only(left: 10),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: c.brand, width: 2)),
      ),
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: c.textSecondary),
      ),
    );
  }
}

class _ProcessTraceCard extends StatefulWidget {
  const _ProcessTraceCard({
    required this.thinking,
    required this.thinkingMs,
    required this.tools,
    required this.streaming,
    required this.startedAt,
  });

  final String? thinking;
  final int? thinkingMs;
  final List<ToolCall> tools;
  final bool streaming;
  final int startedAt;

  @override
  State<_ProcessTraceCard> createState() => _ProcessTraceCardState();
}

class _ProcessTraceCardState extends State<_ProcessTraceCard>
    with TickerProviderStateMixin {
  late final AnimationController _phase = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();
  late final AnimationController _travel = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat();
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..repeat(reverse: true);
  Timer? _timer;
  bool _expanded = true;
  bool _userToggled = false;
  int _elapsed = 0;

  @override
  void initState() {
    super.initState();
    _expanded = widget.streaming;
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant _ProcessTraceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_userToggled) _expanded = widget.streaming;
    if (widget.streaming != oldWidget.streaming) _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    if (!widget.streaming) return;
    _tick();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
  }

  void _tick() {
    if (!mounted || !widget.streaming) return;
    final start = widget.startedAt;
    if (start <= 0) return;
    final value = (DateTime.now().millisecondsSinceEpoch - start) ~/ 1000;
    if (value != _elapsed) {
      setState(() => _elapsed = value < 0 ? 0 : value);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _phase.dispose();
    _travel.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final running = widget.tools.where((t) => t.running).length;
    final hasThinking = (widget.thinking ?? '').trim().isNotEmpty;
    final timed = widget.tools
        .where((t) => t.startedAt > 0)
        .toList(growable: false);
    var toolSpanMs = 0;
    if (timed.isNotEmpty) {
      final ends = timed
          .map((t) => t.finishedAt)
          .whereType<int>()
          .toList(growable: false);
      final end = ends.isEmpty
          ? DateTime.now().millisecondsSinceEpoch
          : ends.reduce((a, b) => a > b ? a : b);
      final start = timed.map((t) => t.startedAt).reduce(
            (a, b) => a < b ? a : b,
          );
      toolSpanMs = (end - start).clamp(0, 1 << 62);
    }
    final accent = running > 0
        ? c.warningText
        : widget.streaming
            ? c.brand
            : c.success;
    final summary = _summary(hasThinking, running, toolSpanMs);
    return Pressable(
      scaleDown: 0.995,
      onTap: () {
        _userToggled = true;
        setState(() => _expanded = !_expanded);
      },
      child: AnimatedSize(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                c.bgElevated.withValues(alpha: 0.72),
                c.bgTertiary.withValues(alpha: 0.36),
              ],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: c.borderSecondary.withValues(alpha: 0.52),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AnimatedBuilder(
                    animation: _phase,
                    builder: (context, _) => CustomPaint(
                      size: const Size.square(22),
                      painter: _LatticePainter(
                        phase: _phase.value * math.pi * 2,
                        active: widget.streaming,
                        tint: accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Text(
                    summary,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: c.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  if (widget.streaming) ...[
                    Text(
                      '${(_elapsed ~/ 60).toString().padLeft(2, '0')}:${(_elapsed % 60).toString().padLeft(2, '0')}',
                      style: TextStyle(
                        fontSize: 10,
                        fontFamily: 'monospace',
                        color: c.textTertiary,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: Text(
                      '⌄',
                      style: TextStyle(fontSize: 13, color: c.textTertiary),
                    ),
                  ),
                ],
              ),
              if (_expanded) ...[
                const SizedBox(height: 10),
                Stack(
                  children: [
                    Positioned.fill(
                      child: AnimatedBuilder(
                        animation: _travel,
                        builder: (context, _) => CustomPaint(
                          painter: _TraceLinePainter(
                            color: widget.streaming
                                ? c.brand
                                : c.borderSecondary,
                            travel: _travel.value,
                            staticLine: !widget.streaming,
                          ),
                        ),
                      ),
                    ),
                    Column(
                      children: [
                        if (hasThinking)
                          _ThoughtStep(
                            title: widget.streaming && running == 0
                                ? '思考中'
                                : widget.thinkingMs != null
                                    ? '思考 ${(widget.thinkingMs! / 1000).toStringAsFixed(1)}s'
                                    : '思考',
                            subtitle: widget.streaming && running == 0
                                ? '正在推理…'
                                : null,
                            node: widget.streaming && running == 0
                                ? c.brand
                                : c.success,
                            active: widget.streaming && running == 0,
                            detail: widget.thinking ?? '',
                            showDetail: widget.streaming,
                            pulse: _pulse,
                          ),
                        for (final call in widget.tools)
                          _ThoughtStep(
                            title: call.display?.isNotEmpty == true
                                ? call.display!
                                : call.name,
                            subtitle: call.running
                                ? '运行中'
                                : call.failed
                                    ? '失败'
                                    : call.finishedAt != null &&
                                            call.startedAt > 0
                                        ? '${((call.finishedAt! - call.startedAt).clamp(0, 1 << 62) / 1000).toStringAsFixed(1)}s'
                                        : '完成',
                            node: call.running
                                ? c.warningText
                                : call.failed
                                    ? c.danger
                                    : c.success,
                            active: call.running,
                            detail: call.detail ?? '',
                            showDetail: false,
                            pulse: _pulse,
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _summary(bool hasThinking, int running, int toolSpanMs) {
    if (widget.streaming && running > 0) {
      return '正在执行 ${widget.tools.length} 步';
    }
    if (widget.streaming && hasThinking) return '思考中';
    if (widget.streaming) return '准备中…';
    final parts = <String>[];
    if (hasThinking) {
      parts.add(
        widget.thinkingMs != null
            ? '思考 ${(widget.thinkingMs! / 1000).toStringAsFixed(1)}s'
            : '思考',
      );
    }
    if (widget.tools.isNotEmpty) parts.add('${widget.tools.length} 步工具');
    if (toolSpanMs > 0) {
      parts.add('用时 ${(toolSpanMs / 1000).toStringAsFixed(1)}s');
    }
    return parts.isEmpty ? '过程' : parts.join(' · ');
  }
}

class _LatticePainter extends CustomPainter {
  _LatticePainter({
    required this.phase,
    required this.active,
    required this.tint,
  });

  final double phase;
  final bool active;
  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    final gap = size.shortestSide * 0.14;
    final cell = (size.shortestSide - gap * 3) / 4;
    for (var r = 0; r < 4; r++) {
      for (var col = 0; col < 4; col++) {
        final wave = active
            ? math.pow((math.sin(phase - (r + col) * 0.52) + 1) / 2, 1.8)
                .toDouble()
            : 0.14;
        final alpha = (0.10 + 0.90 * wave).clamp(0.0, 1.0);
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(col * (cell + gap), r * (cell + gap), cell, cell),
          Radius.circular(cell * 0.30),
        );
        canvas.drawRRect(
          rect,
          Paint()..color = tint.withValues(alpha: alpha),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LatticePainter old) =>
      old.phase != phase || old.active != active || old.tint != tint;
}

class _TraceLinePainter extends CustomPainter {
  _TraceLinePainter({
    required this.color,
    required this.travel,
    this.staticLine = false,
  });

  final Color color;
  final double travel;
  final bool staticLine;

  @override
  void paint(Canvas canvas, Size size) {
    const x = 9.0;
    const top = 7.0;
    final bottom = size.height - 7.0;
    if (bottom <= top) return;
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: staticLine
            ? [
                Colors.transparent,
                color.withValues(alpha: 0.75),
                color.withValues(alpha: 0.35),
                Colors.transparent,
              ]
            : [
                Colors.transparent,
                color.withValues(alpha: 0.55),
                color.withValues(alpha: 0.30),
                Colors.transparent,
              ],
      ).createShader(Rect.fromLTWH(0, top, 1, bottom - top))
      ..strokeWidth = 1;
    canvas.drawLine(const Offset(x, top), Offset(x, bottom), paint);
    if (!staticLine) {
      final y = top + (bottom - top) * travel;
      canvas.drawCircle(
        Offset(x, y),
        7,
        Paint()..color = color.withValues(alpha: 0.12),
      );
      canvas.drawCircle(
        Offset(x, y),
        1.8,
        Paint()..color = color.withValues(alpha: 0.85),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TraceLinePainter old) =>
      old.travel != travel ||
      old.color != color ||
      old.staticLine != staticLine;
}

class _ThoughtStep extends StatefulWidget {
  const _ThoughtStep({
    required this.title,
    required this.subtitle,
    required this.node,
    required this.active,
    required this.detail,
    required this.showDetail,
    required this.pulse,
  });

  final String title;
  final String? subtitle;
  final Color node;
  final bool active;
  final String detail;
  final bool showDetail;
  final Animation<double> pulse;

  @override
  State<_ThoughtStep> createState() => _ThoughtStepState();
}

class _ThoughtStepState extends State<_ThoughtStep> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final hasDetail = widget.detail.trim().isNotEmpty;
    return Pressable(
      enabled: hasDetail,
      scaleDown: 0.995,
      onTap: () => setState(() => _open = !_open),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 18,
              child: Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Center(
                  child: _NodeDot(
                    color: widget.node,
                    active: widget.active,
                    pulse: widget.pulse,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: c.textSecondary,
                          ),
                        ),
                      ),
                      if (widget.subtitle != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          widget.subtitle!,
                          style: TextStyle(
                            fontSize: 10,
                            color: c.textTertiary,
                          ),
                        ),
                      ],
                      if (hasDetail) ...[
                        const SizedBox(width: 5),
                        Text(
                          _open ? '⌃' : '⌄',
                          style: TextStyle(
                            fontSize: 11,
                            color: c.textTertiary,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (_open && hasDetail)
                    Text(
                      widget.detail,
                      maxLines: 10,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        height: 16 / 11,
                        color: c.textTertiary,
                      ),
                    )
                  else if (widget.showDetail && hasDetail)
                    Text(
                      widget.detail.length > 90
                          ? widget.detail.substring(widget.detail.length - 90)
                          : widget.detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        height: 15 / 10.5,
                        color: c.textTertiary.withValues(alpha: 0.82),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NodeDot extends StatelessWidget {
  const _NodeDot({
    required this.color,
    required this.active,
    required this.pulse,
  });

  final Color color;
  final bool active;
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    if (!active) {
      return Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
    }
    return AnimatedBuilder(
      animation: pulse,
      builder: (context, _) {
        final alpha = 0.55 + 0.45 * pulse.value;
        return Container(
          width: 15,
          height: 15,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.13),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: color.withValues(alpha: alpha),
                shape: BoxShape.circle,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RemoteImage extends StatelessWidget {
  const _RemoteImage({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: SyncRepository().imageBytes(url),
      builder: (context, snap) {
        final bytes = snap.data;
        if (bytes == null) return const SizedBox.shrink();
        return ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.memory(
            bytes,
            fit: BoxFit.cover,
            width: double.infinity,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
        );
      },
    );
  }
}

class _ComposerArea extends StatelessWidget {
  const _ComposerArea({
    required this.input,
    required this.busy,
    required this.queued,
    required this.pending,
    required this.reply,
    required this.onRemoveQueued,
    required this.onCancelReply,
    required this.onRemovePending,
    required this.onPick,
    required this.onSend,
    required this.onStop,
  });

  final TextEditingController input;
  final bool busy;
  final List<QueuedTurn> queued;
  final List<OutgoingAttachment> pending;
  final ReplyTarget? reply;
  final ValueChanged<String> onRemoveQueued;
  final VoidCallback onCancelReply;
  final ValueChanged<int> onRemovePending;
  final VoidCallback onPick;
  final VoidCallback onSend;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (queued.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: SizedBox(
                  height: 34,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final q in queued)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Pressable(
                            onTap: () => onRemoveQueued(q.id),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: c.bgElevated.withValues(alpha: 0.8),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: c.borderPrimary),
                              ),
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      q.text,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: c.textSecondary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.close,
                                    size: 13,
                                    color: c.textTertiary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            if (pending.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (var i = 0; i < pending.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Pressable(
                            onTap: () => onRemovePending(i),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: c.bgElevated.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: c.borderPrimary),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.attach_file,
                                    size: 13,
                                    color: c.textSecondary,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    pending[i].name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: c.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            if (reply != null)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                decoration: BoxDecoration(
                  color: c.bgElevated.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        reply!.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                    Pressable(
                      onTap: onCancelReply,
                      child: Icon(
                        Icons.close,
                        size: 16,
                        color: c.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            Glass(
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Pressable(
                      onTap: onPick,
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: c.bgTertiary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.add,
                          size: 20,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 40),
                        child: TextField(
                          controller: input,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => onSend(),
                          style: TextStyle(
                            fontSize: 15,
                            height: 21 / 15,
                            color: c.textPrimary,
                          ),
                          cursorColor: c.brand,
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            hintText: '跟管家说点什么…',
                            hintStyle: TextStyle(
                              fontSize: 15,
                              color: c.textTertiary,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 10,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (busy)
                      Pressable(
                        onTap: onStop,
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: c.bgTertiary,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Container(
                              width: 11,
                              height: 11,
                              decoration: BoxDecoration(
                                color: c.textPrimary,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (busy) const SizedBox(width: 6),
                    Pressable(
                      onTap: onSend,
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: c.brand,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            '↑',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: c.onBrand,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


class _InlineBrowserCard extends ConsumerWidget {
  const _InlineBrowserCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(browserProvider);
    if (!state.visible || state.frame == null) return const SizedBox.shrink();
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Pressable(
        onTap: () => context.push('/browser'),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: c.bgElevated,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.borderPrimary),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 7, 10, 5),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: state.error != null ? c.danger : c.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        state.url.isEmpty ? '浏览器' : state.url,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.open_in_full,
                      size: 13,
                      color: c.textTertiary,
                    ),
                  ],
                ),
              ),
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(14),
                ),
                child: Image.memory(
                  state.frame!,
                  height: 150,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.low,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
