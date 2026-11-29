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
import '../../core/system/native_media.dart';
import '../../core/system/native_voice.dart';
import '../../core/theme/octop_theme.dart';
import '../../core/theme/octop_tokens.dart';
import '../../core/ws/chat_socket.dart';
import '../../state/app_events.dart';
import '../../state/brief_controller.dart';
import '../../state/browser_controller.dart';
import '../../state/chat_controller.dart';
import '../../state/composer_overlay.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/expert_avatar.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/octop_icons.dart';
import '../../widgets/markdown/octop_markdown.dart';
import 'photo_picker.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen>
    with SingleTickerProviderStateMixin {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<OutgoingAttachment> _pending = [];
  List<RelationItem> _relations = const [];
  bool _follow = true;
  int _lastTail = -1;
  int _lastCount = -1;

  // 内联附件面板：0 = 关闭，halfFraction = 半屏，1.0 = 全屏相册。
  late final AnimationController _mediaCtrl;
  bool _mediaOpen = false;
  bool _mediaExpanded = false;
  double _mediaAreaHeight = 800;

  // 语音：云端是否配置了 STT / 麦克风权限 / 正在录音的状态。
  bool? _voiceConfigured;
  bool? _voicePermission;
  bool _recording = false;
  bool _voiceCancelled = false;
  bool _voicePressing = false;
  DateTime? _recordStartedAt;
  Timer? _voiceTick;
  int _recordSeconds = 0;

  @override
  void initState() {
    super.initState();
    _mediaCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _scroll.addListener(_onScroll);
    _loadRelations();
    _loadVoiceState();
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

  Future<void> _loadVoiceState() async {
    Map<String, dynamic>? active;
    bool? permission;
    try {
      active = await SyncRepository().voiceActive();
    } catch (_) {
      // 查询失败按“未知”处理，点麦克风时再提示
    }
    try {
      permission = await NativeVoice.hasPermission();
    } catch (_) {
      permission = null;
    }
    if (!mounted) return;
    setState(() {
      if (active != null) {
        _voiceConfigured = '${active['stt'] ?? ''}'.trim().isNotEmpty;
      }
      _voicePermission = permission;
    });
  }

  @override
  void dispose() {
    _voiceTick?.cancel();
    if (_recording) {
      _recording = false;
      unawaited(NativeVoice.cancel());
    }
    try {
      ref.read(composerOverlayProvider.notifier).state = false;
    } catch (_) {
      // 页面销毁时忽略 provider 访问异常
    }
    _mediaCtrl.dispose();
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
    if (!atBottom &&
        _follow &&
        _scroll.position.userScrollDirection == ScrollDirection.reverse) {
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
    if (!_follow || (chat.messages.length == _lastCount && tail == _lastTail)) {
      return;
    }
    _lastTail = tail;
    _lastCount = chat.messages.length;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || !_follow) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  /// 原生端 `readAttachment` 的上限：超过 12 MB 直接丢弃，不弹错误。
  static const int _maxAttachmentBytes = 12 * 1024 * 1024;

  Future<void> _pickFile() => _pick(
    FileType.custom,
    allowedExtensions: const [
      'pdf',
      'txt',
      'md',
      'json',
      'csv',
      'log',
      'png',
      'jpg',
      'jpeg',
      'gif',
      'webp',
      'heic',
    ],
  );

  Future<void> _pick(FileType type, {List<String>? allowedExtensions}) async {
    List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
        type: type,
        allowedExtensions: allowedExtensions,
      );
    } catch (_) {
      return;
    }
    if (files.isEmpty) return;
    final additions = <OutgoingAttachment>[];
    for (final file in files) {
      final bytes = await _readAttachment(file);
      if (bytes == null) continue;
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

  /// 读附件并执行 12 MB 上限；读不到或超限都返回 null。
  Future<Uint8List?> _readAttachment(PlatformFile file) async {
    try {
      final length = await file.length();
      if (length != null && length > _maxAttachmentBytes) return null;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty || bytes.length > _maxAttachmentBytes) return null;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _capturePhoto() async {
    ({String name, Uint8List bytes})? shot;
    var failed = false;
    try {
      shot = await NativeMedia.capture();
    } catch (_) {
      shot = null;
      failed = true;
    }
    final captured = shot;
    if (!mounted) return;
    if (failed) {
      _toast('无法打开相机');
      return;
    }
    if (captured == null) return;
    if (captured.bytes.isEmpty || captured.bytes.length > _maxAttachmentBytes) {
      return;
    }
    final name = captured.name.isEmpty ? 'photo.jpg' : captured.name;
    setState(() {
      _pending.add(
        OutgoingAttachment(
          name: name,
          mime: _mimeOf(name),
          bytes: captured.bytes,
        ),
      );
    });
  }

  double _halfFraction(double screenH) {
    return (304 / screenH).clamp(0.28, 0.62);
  }

  void _toggleMediaPanel() {
    if (_mediaOpen) {
      _closeMediaPanel();
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    ref.read(composerOverlayProvider.notifier).state = true;
    _mediaCtrl.value = 0;
    final screenH = _mediaAreaHeight;
    setState(() {
      _mediaOpen = true;
      _mediaExpanded = false;
    });
    _mediaCtrl.animateTo(
      _halfFraction(screenH),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _closeMediaPanel() async {
    if (!_mediaOpen) return;
    try {
      await _mediaCtrl.animateTo(
        0,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeInCubic,
      );
    } catch (_) {
      // 动画被新的打开动作打断时忽略
    }
    if (!mounted || _mediaCtrl.value > 0.001) return;
    setState(() {
      _mediaOpen = false;
      _mediaExpanded = false;
    });
    ref.read(composerOverlayProvider.notifier).state = false;
  }

  void _expandMediaPanel() {
    if (!_mediaOpen) return;
    setState(() => _mediaExpanded = true);
    _mediaCtrl.animateTo(
      1.0,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _collapseMediaPanel() {
    if (!_mediaOpen) return;
    final screenH = _mediaAreaHeight;
    setState(() => _mediaExpanded = false);
    _mediaCtrl.animateTo(
      _halfFraction(screenH),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _onMediaDragStart() {
    _mediaCtrl.stop();
  }

  void _onMediaDrag(double dy) {
    final screenH = _mediaAreaHeight;
    _mediaCtrl.value = (_mediaCtrl.value - dy / screenH).clamp(0.0, 1.0);
  }

  void _onMediaDragEnd(double velocity) {
    if (!_mediaOpen) return;
    final screenH = _mediaAreaHeight;
    final half = _halfFraction(screenH);
    final value = _mediaCtrl.value;
    if (value < half * 0.72 || velocity > 700) {
      _closeMediaPanel();
      return;
    }
    if (value > (half + 1) / 2 || velocity < -700) {
      _expandMediaPanel();
      return;
    }
    setState(() => _mediaExpanded = false);
    _mediaCtrl.animateTo(
      half,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _onMediaAction(ComposerMediaAction action) async {
    await _closeMediaPanel();
    if (!mounted) return;
    if (action == ComposerMediaAction.camera) {
      await _capturePhoto();
    } else {
      await _pickFile();
    }
  }

  void _onMediaSend(List<PickedPhoto> photos) {
    final additions = <OutgoingAttachment>[];
    for (final photo in photos) {
      if (photo.bytes.isEmpty || photo.bytes.length > _maxAttachmentBytes) {
        continue;
      }
      additions.add(
        OutgoingAttachment(
          name: photo.name,
          mime: photo.mime,
          bytes: photo.bytes,
        ),
      );
    }
    if (additions.isNotEmpty) {
      setState(() => _pending.addAll(additions));
    }
    _closeMediaPanel();
  }

  Future<bool> _ensureVoicePermission() async {
    if (_voicePermission == true) return true;
    var ok = false;
    try {
      ok = await NativeVoice.requestPermission();
    } catch (_) {
      ok = false;
    }
    if (mounted) setState(() => _voicePermission = ok);
    return ok;
  }

  Future<void> _onMicTap() async {
    if (_voiceConfigured == false) {
      _toast('云端未配置语音转写');
      return;
    }
    if (_voicePermission != true) {
      final ok = await _ensureVoicePermission();
      if (!mounted) return;
      _toast(ok ? '已获得麦克风权限，长按说话' : '没有麦克风权限');
      return;
    }
    _toast('长按麦克风说话，上滑取消');
  }

  Future<void> _onMicLongPressStart() async {
    _voicePressing = true;
    if (_voiceConfigured == false) {
      _voicePressing = false;
      _toast('云端未配置语音转写');
      return;
    }
    if (_recording) return;
    if (_voicePermission != true) {
      final ok = await _ensureVoicePermission();
      _voicePressing = false;
      if (!mounted) return;
      _toast(ok ? '已获得麦克风权限，请再长按说话' : '没有麦克风权限');
      return;
    }
    var started = false;
    try {
      started = await NativeVoice.start();
    } catch (_) {
      started = false;
    }
    if (!started) {
      _voicePressing = false;
      _toast('无法开始录音');
      return;
    }
    if (!_voicePressing || !mounted) {
      try {
        await NativeVoice.cancel();
      } catch (_) {
        // 已松手，直接丢弃这段录音
      }
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      _recording = true;
      _voiceCancelled = false;
      _recordStartedAt = DateTime.now();
      _recordSeconds = 0;
    });
    _voiceTick?.cancel();
    _voiceTick = Timer.periodic(const Duration(milliseconds: 200), (_) {
      final start = _recordStartedAt;
      if (!mounted || !_recording || start == null) return;
      final seconds = DateTime.now().difference(start).inMilliseconds ~/ 1000;
      if (seconds != _recordSeconds) setState(() => _recordSeconds = seconds);
    });
  }

  void _onMicMove(double dy) {
    if (!_recording) return;
    final cancel = dy < -60;
    if (cancel != _voiceCancelled) {
      setState(() => _voiceCancelled = cancel);
    }
  }

  Future<void> _onMicLongPressEnd() async {
    _voicePressing = false;
    if (!_recording) return;
    final cancelled = _voiceCancelled;
    final started = _recordStartedAt;
    _voiceTick?.cancel();
    _voiceTick = null;
    setState(() {
      _recording = false;
      _voiceCancelled = false;
      _recordStartedAt = null;
    });
    if (cancelled) {
      try {
        await NativeVoice.cancel();
      } catch (_) {
        // 取消失败无需打扰用户
      }
      return;
    }
    VoiceClip? clip;
    try {
      clip = await NativeVoice.stop();
    } catch (_) {
      clip = null;
    }
    if (!mounted) return;
    if (clip == null) {
      _toast('录音失败，请重试');
      return;
    }
    final duration = clip.durationMs > 0
        ? clip.durationMs
        : (started == null
              ? 0
              : DateTime.now().difference(started).inMilliseconds);
    if (duration < 500) {
      _toast('说话时间太短');
      return;
    }
    await _transcribeAndSend(clip);
  }

  Future<void> _onMicLongPressCancel() async {
    _voicePressing = false;
    if (!_recording) return;
    _voiceTick?.cancel();
    _voiceTick = null;
    setState(() {
      _recording = false;
      _voiceCancelled = false;
      _recordStartedAt = null;
    });
    try {
      await NativeVoice.cancel();
    } catch (_) {
      // 忽略
    }
  }

  Future<void> _transcribeAndSend(VoiceClip clip) async {
    Uint8List bytes;
    try {
      bytes = await File(clip.path).readAsBytes();
    } catch (_) {
      if (mounted) _toast('读取录音失败');
      return;
    }
    if (bytes.isEmpty) {
      if (mounted) _toast('录音为空');
      return;
    }
    final repo = SyncRepository();
    final text = await repo.transcribeVoice(bytes, clip.name, clip.mime);
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      _toast('转写失败，请再试一次');
      return;
    }
    _input.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _send();
    // 音频留档：失败不影响已发出的文字。
    final agentId = ref.read(workspaceProvider).activeAgentId;
    if (agentId.isNotEmpty) {
      unawaited(() async {
        try {
          await repo.uploadChatAttachment(agentId, bytes, clip.name, clip.mime);
        } catch (_) {
          // 留档失败忽略
        }
      }());
    }
  }

  String _mimeOf(String name) {
    final ext = name.split('.').last.toLowerCase();
    return switch (ext) {
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      'pdf' => 'application/pdf',
      'txt' || 'md' || 'log' || 'json' || 'csv' => 'text/plain',
      _ => 'application/octet-stream',
    };
  }

  Future<void> _applyShare(AppEventsState events) async {
    final additions = <OutgoingAttachment>[];
    for (final path in events.paths) {
      try {
        final file = File(path);
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty || bytes.length > _maxAttachmentBytes) continue;
        final name = path.split(Platform.pathSeparator).last;
        additions.add(
          OutgoingAttachment(name: name, mime: _mimeOf(name), bytes: bytes),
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
              (e.parentAgentId == agent.id || e.createdByAgentId == agent.id),
        )
        .toList(growable: false);
    _scheduleFollow(chat);

    final topInset = MediaQuery.paddingOf(context).top;
    final showStatus = chat.busy || chat.socketState != SocketState.open;
    final headerSpace =
        topInset + 152 + (workers.isNotEmpty ? 28 : 0) + (showStatus ? 19 : 0);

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
                    bottom: 100,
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
          ),
        ),
        // 底部只做「模糊 + 长距离淡出」：和原生一样，不额外铺一层色块。
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: ClipRect(
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x00FFFFFF),
                    Color(0x80FFFFFF),
                    Color(0xFFFFFFFF),
                  ],
                  stops: [0, 0.45, 1],
                ).createShader(Offset.zero & bounds.size),
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: Container(
                    height: 190,
                    color: (c.isDark ? Colors.black : Colors.white).withValues(
                      alpha: 0.16,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        // 输入条下方再补一道短渐隐，避免消息字从安全区/输入条边缘透出来。
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withValues(alpha: 0),
                    (c.isDark ? Colors.black : Colors.white).withValues(
                      alpha: 0.94,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, constraints) {
              _mediaAreaHeight = constraints.maxHeight;
              return AnimatedBuilder(
                animation: _mediaCtrl,
                builder: (context, _) {
                  final half = _halfFraction(_mediaAreaHeight);
                  final value = _mediaCtrl.value;
                  final t = value <= half
                      ? 0.0
                      : ((value - half) / (1 - half)).clamp(0.0, 1.0);
                  final out = ((t - 0.6) / 0.4).clamp(0.0, 1.0);
                  return Stack(
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: _mediaOpen ? value * _mediaAreaHeight : 0,
                        child: _mediaOpen
                            ? ComposerMediaPanel(
                                maxCount: 9,
                                t: t,
                                out: out,
                                mediaTop: topInset,
                                expanded: _mediaExpanded,
                                onDragStart: _onMediaDragStart,
                                onDrag: _onMediaDrag,
                                onDragEnd: _onMediaDragEnd,
                                onCollapse: _collapseMediaPanel,
                                onClose: _closeMediaPanel,
                                onExpand: _expandMediaPanel,
                                onCamera: () =>
                                    _onMediaAction(ComposerMediaAction.camera),
                                onFile: () =>
                                    _onMediaAction(ComposerMediaAction.file),
                                onSend: _onMediaSend,
                              )
                            : const SizedBox.shrink(),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: _mediaOpen ? value * _mediaAreaHeight : 0,
                        child: IgnorePointer(
                          ignoring: out > 0.6,
                          child: Opacity(
                            opacity: (1 - out).clamp(0.0, 1.0),
                            child: _ComposerArea(
                              input: _input,
                              busy: chat.busy,
                              failed:
                                  !chat.busy &&
                                  chat.messages.isNotEmpty &&
                                  !chat.messages.last.fromUser &&
                                  chat.messages.last.text.startsWith('⚠'),
                              queued: chat.queued,
                              pending: _pending,
                              reply: chat.replyTo,
                              onRemoveQueued: controller.removeQueued,
                              onCancelReply: controller.cancelReply,
                              onRemovePending: (index) =>
                                  setState(() => _pending.removeAt(index)),
                              onRetry: controller.retryLastTurn,
                              onCapture: _capturePhoto,
                              onAttach: _toggleMediaPanel,
                              onInputTap: _closeMediaPanel,
                              onSend: _send,
                              onStop: controller.stopTurn,
                              voiceEnabled: _voiceConfigured != false,
                              lifted: _mediaOpen,
                              onMicTap: _onMicTap,
                              onMicDown: _onMicLongPressStart,
                              onMicMove: _onMicMove,
                              onMicUp: _onMicLongPressEnd,
                              onMicCancel: _onMicLongPressCancel,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
        if (_recording)
          Positioned(
            left: 0,
            right: 0,
            bottom: 128,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.82),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.22),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _MicGlyph(
                            color: _voiceCancelled
                                ? const Color(0xFFFF6B6B)
                                : Colors.white,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${(_recordSeconds ~/ 60).toString().padLeft(2, '0')}:${(_recordSeconds % 60).toString().padLeft(2, '0')}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              fontFamily: 'monospace',
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _voiceCancelled ? '松开取消' : '松开发送 · 上滑取消',
                        style: TextStyle(
                          fontSize: 11,
                          color: _voiceCancelled
                              ? const Color(0xFFFF6B6B)
                              : Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (!_follow && chat.messages.isNotEmpty && !_mediaOpen)
          Positioned(
            left: 0,
            right: 0,
            bottom: 100,
            child: Center(
              child: Pressable(
                onTap: () {
                  setState(() => _follow = true);
                  if (_scroll.hasClients) {
                    _scroll.animateTo(
                      _scroll.position.maxScrollExtent,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                    );
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: c.bgElevated.withValues(
                      alpha: c.isDark ? 0.9 : 0.88,
                    ),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: c.borderSecondary),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.10),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '↓',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: c.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '回到最新',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: c.textSecondary,
                        ),
                      ),
                    ],
                  ),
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
      return '正在使用：${_toolNameOf(runningTool)}';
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

/// 长按复制：和原生一样，写入剪贴板并给一次长按触感。
void _copyText(String text) {
  Clipboard.setData(ClipboardData(text: text));
  HapticFeedback.mediumImpact();
}

/// 人话名：服务端给了 display 就用它，否则查本地映射（对齐原生 toolNameOf）。
String _toolNameOf(ToolCall call) {
  final display = call.display?.trim();
  if (display != null && display.isNotEmpty) return display;
  return _toolLabel(call.name);
}

/// 工具名 → 人话。未知的原样显示，不猜。
String _toolLabel(String name) {
  if (name.startsWith('phone_contacts')) return '读取通讯录';
  if (name.startsWith('phone_sms')) return '读取短信';
  if (name.startsWith('phone_calendar')) return '读取日程';
  if (name.startsWith('phone_notifications')) return '读取通知';
  if (name.startsWith('phone_location')) return '读取位置';
  if (name.startsWith('phone_photos')) return '读取相册';
  if (name.startsWith('phone_alarm_set')) return '设定闹钟';
  if (name.startsWith('phone_alarm_open')) return '打开闹钟列表';
  if (name.startsWith('phone_weather')) return '查看天气';
  if (name == 'ask_agent') return '派给专家';
  if (name == 'agent_list') return '查看智能体';
  if (name == 'agent_create') return '新建队员';
  if (name.startsWith('ticket_')) return '工单操作';
  if (name.startsWith('memory_')) return '检索记忆';
  if (name.startsWith('relation_')) return '关系簿';
  if (name.startsWith('cronjob_')) return '定时任务';
  if (name.startsWith('web_search')) return '联网搜索';
  if (name.startsWith('web_fetch')) return '读取网页';
  return name;
}

/// 从 URL 取域名用于浏览器卡片标题；解析失败就原样截断。
String _browserHost(String url) {
  if (url.trim().isEmpty) return '';
  final host = Uri.tryParse(url)?.host ?? '';
  final value = host.isEmpty ? url : host;
  return value.startsWith('www.') ? value.substring(4) : value;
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

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final top = MediaQuery.paddingOf(context).top;
    final height =
        top + 152 + (workers.isNotEmpty ? 28 : 0) + (showStatus ? 19 : 0);
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ClipRect(
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (bounds) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFFFFFFF),
                      Color(0xF0FFFFFF),
                      Color(0x00FFFFFF),
                    ],
                    stops: [0, 0.62, 1],
                  ).createShader(Offset.zero & bounds.size),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: c.isDark
                              ? [
                                  Colors.black.withValues(alpha: 0.55),
                                  Colors.black.withValues(alpha: 0.30),
                                  Colors.black.withValues(alpha: 0),
                                ]
                              : [
                                  Colors.white.withValues(alpha: 0.66),
                                  Colors.white.withValues(alpha: 0.40),
                                  Colors.white.withValues(alpha: 0),
                                ],
                          stops: const [0, 0.62, 1],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Stack(
            children: [
              Positioned(
                left: 18,
                right: 18,
                top: top + 6,
                child: Row(
                  children: [
                    _HeaderCircle(
                      onTap: onSettings,
                      child: TabIcon(
                        TabGlyph.settings,
                        color: c.textPrimary,
                        size: 19,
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
                          accent: agent == null ? c.brand : Color(agent!.color),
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
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                              ),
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
        ],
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
    ('不错过你关心的事', '重要的进展和变化，不用你亲自去翻', '最近有什么跟我有关的重要消息吗？挑要紧的说。', TabGlyph.digest),
    ('随手说，我帮你记着', '琐事和灵感都记好，随时找得到', '帮我记一件事：', TabGlyph.note),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final now = DateFormat('HH:mm').format(DateTime.now());
    return SingleChildScrollView(
      padding: EdgeInsets.only(top: topPadding, bottom: 100),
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
                      if (i > 0) Container(height: 1, color: c.borderSecondary),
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
                                  crossAxisAlignment: CrossAxisAlignment.start,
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
      child: GestureDetector(
        onLongPress: () => _copyText(text),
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
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 2),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.09),
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 15,
              height: 24 / 15,
              color: c.textPrimary,
            ),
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
          constraints: BoxConstraints(
            maxWidth: (MediaQuery.sizeOf(context).width - 36) * 0.9,
          ),
          child: _ChatApprovalCard(message: message, onDecide: onDecide),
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
                  border: Border.all(color: c.brand.withValues(alpha: 0.22)),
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
          maxWidth: (MediaQuery.sizeOf(context).width - 36) * 0.9,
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
                child: GestureDetector(
                  onLongPress: () => _copyText(message.text),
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
                      // 流式时不画阴影：气泡每个 token 都在变高，阴影层跟着重建，
                      // 部分机型上会闪。收尾后再恢复（对齐原生）。
                      boxShadow: streaming
                          ? null
                          : [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.04),
                                blurRadius: 12,
                                offset: const Offset(0, 2),
                              ),
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.09),
                                blurRadius: 8,
                                offset: const Offset(0, 4),
                              ),
                            ],
                    ),
                    child: OctopMarkdown(
                      text: message.text,
                      fontSize: 15,
                      lineHeight: 24,
                      streaming: streaming,
                      imageLoader: (url, {required auth}) =>
                          SyncRepository().downloadBytes(url, auth: auth),
                      onOpenUrl: (url) => HapticFeedback.selectionClick(),
                      onOpenBrief: onOpenBrief,
                    ),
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
                    onTap: () =>
                        Clipboard.setData(ClipboardData(text: message.text)),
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
}

class _ChatApprovalCard extends StatelessWidget {
  const _ChatApprovalCard({required this.message, required this.onDecide});

  final ChatMessage message;
  final ValueChanged<bool> onDecide;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final risk = message.approvalRisk;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.warningText.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.warningText.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '需要你确认',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: c.warningText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            message.approvalAction ?? '',
            style: TextStyle(
              fontSize: 13,
              height: 19 / 13,
              color: c.textPrimary,
            ),
          ),
          if (risk != null && risk.trim().isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              '风险：$risk',
              style: TextStyle(fontSize: 11, color: c.textTertiary),
            ),
          ],
          if (message.approvalDone) ...[
            const SizedBox(height: 8),
            Text(
              message.approvalAllowed ? '已同意，继续执行' : '已拒绝',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: message.approvalAllowed ? c.success : c.danger,
              ),
            ),
          ] else ...[
            const SizedBox(height: 10),
            Row(
              children: [
                _DecisionButton(
                  text: '拒绝',
                  background: c.bgTertiary,
                  foreground: c.textSecondary,
                  onTap: () => onDecide(false),
                ),
                const SizedBox(width: 8),
                _DecisionButton(
                  text: '同意',
                  background: c.success,
                  foreground: Colors.white,
                  onTap: () => onDecide(true),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DecisionButton extends StatelessWidget {
  const _DecisionButton({
    required this.text,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final String text;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: foreground,
          ),
        ),
      ),
    );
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
      final start = timed
          .map((t) => t.startedAt)
          .reduce((a, b) => a < b ? a : b);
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
                            title: _toolNameOf(call),
                            subtitle: call.running
                                ? '运行中'
                                : call.failed
                                ? '失败'
                                : call.finishedAt != null && call.startedAt > 0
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
            ? math
                  .pow((math.sin(phase - (r + col) * 0.52) + 1) / 2, 1.8)
                  .toDouble()
            : 0.14;
        final alpha = (0.10 + 0.90 * wave).clamp(0.0, 1.0);
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(col * (cell + gap), r * (cell + gap), cell, cell),
          Radius.circular(cell * 0.30),
        );
        canvas.drawRRect(rect, Paint()..color = tint.withValues(alpha: alpha));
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
                          style: TextStyle(fontSize: 10, color: c.textTertiary),
                        ),
                      ],
                      if (hasDetail) ...[
                        const SizedBox(width: 5),
                        Text(
                          _open ? '⌃' : '⌄',
                          style: TextStyle(fontSize: 11, color: c.textTertiary),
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
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: Image.memory(
              bytes,
              fit: BoxFit.fitWidth,
              width: double.infinity,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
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
    required this.failed,
    required this.queued,
    required this.pending,
    required this.reply,
    required this.onRemoveQueued,
    required this.onCancelReply,
    required this.onRemovePending,
    required this.onRetry,
    required this.onCapture,
    required this.onAttach,
    required this.onInputTap,
    required this.onSend,
    required this.onStop,
    required this.voiceEnabled,
    required this.lifted,
    required this.onMicTap,
    required this.onMicDown,
    required this.onMicMove,
    required this.onMicUp,
    required this.onMicCancel,
  });

  final TextEditingController input;
  final bool busy;
  final bool failed;
  final List<QueuedTurn> queued;
  final List<OutgoingAttachment> pending;
  final ReplyTarget? reply;
  final ValueChanged<String> onRemoveQueued;
  final VoidCallback onCancelReply;
  final ValueChanged<int> onRemovePending;
  final VoidCallback onRetry;
  final VoidCallback onCapture;
  final VoidCallback onAttach;
  final VoidCallback onInputTap;
  final VoidCallback onSend;
  final VoidCallback onStop;
  final bool voiceEnabled;
  final bool lifted;
  final VoidCallback onMicTap;
  final VoidCallback onMicDown;
  final ValueChanged<double> onMicMove;
  final VoidCallback onMicUp;
  final VoidCallback onMicCancel;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final input = this.input;
    final busy = this.busy;
    final queued = this.queued;
    final pending = this.pending;
    final reply = this.reply;
    final onSend = this.onSend;
    final onStop = this.onStop;
    final onCancelReply = this.onCancelReply;
    final onRemoveQueued = this.onRemoveQueued;
    final onRemovePending = this.onRemovePending;
    return SafeArea(
      top: false,
      bottom: !lifted,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 失败提示（⚠ 开头）落在最后一条时，给一个明确的重试入口。
          if (failed)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
              child: Row(
                children: [
                  Pressable(
                    scaleDown: 0.95,
                    onTap: onRetry,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: c.bgTertiary,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '重试',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (pending.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
              child: SizedBox(
                width: double.infinity,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i < pending.length; i++)
                        Padding(
                          padding: EdgeInsets.only(
                            right: i == pending.length - 1 ? 0 : 8,
                          ),
                          child: _PendingThumb(
                            item: pending[i],
                            onRemove: () => onRemovePending(i),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          if (queued.isNotEmpty)
            _QueuedStrip(items: queued, onRemove: onRemoveQueued),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: input,
              builder: (context, value, _) {
                final canSend = value.text.trim().isNotEmpty;
                return _ComposerGlass(
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 引用条放在输入框容器内部的最上缘（对齐原生 Composer）。
                        if (reply != null)
                          _ReplyBar(reply: reply, onCancel: onCancelReply),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Pressable(
                              scaleDown: 0.92,
                              onTap: onCapture,
                              child: _ComposerIconButton(
                                size: 38,
                                child: CameraGlyph(
                                  color: c.textPrimary,
                                  size: 19,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Pressable(
                              scaleDown: 0.9,
                              onTap: onAttach,
                              child: Container(
                                width: 28,
                                height: 38,
                                alignment: Alignment.center,
                                child: Text(
                                  '+',
                                  style: TextStyle(
                                    fontSize: 22,
                                    height: 1,
                                    color: c.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Listener(
                                behavior: HitTestBehavior.translucent,
                                onPointerDown: (_) => onInputTap(),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 40,
                                  ),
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
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            vertical: 10,
                                          ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: onMicTap,
                              onLongPressStart: (_) => onMicDown(),
                              onLongPressMoveUpdate: (details) =>
                                  onMicMove(details.offsetFromOrigin.dy),
                              onLongPressEnd: (_) => onMicUp(),
                              onLongPressCancel: onMicCancel,
                              child: SizedBox(
                                width: 36,
                                height: 40,
                                child: Center(
                                  child: _MicGlyph(
                                    color: voiceEnabled
                                        ? c.textPrimary
                                        : c.textTertiary.withValues(
                                            alpha: 0.45,
                                          ),
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (busy && canSend) ...[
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
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: c.textPrimary,
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Pressable(
                              onTap: busy && !canSend
                                  ? onStop
                                  : (canSend ? onSend : null),
                              child: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: canSend || busy
                                      ? c.brand
                                      : c.bgTertiary,
                                  shape: BoxShape.circle,
                                ),
                                child: Center(
                                  child: busy && !canSend
                                      ? Container(
                                          width: 11,
                                          height: 11,
                                          decoration: BoxDecoration(
                                            color: c.onBrand,
                                            borderRadius: BorderRadius.circular(
                                              2,
                                            ),
                                          ),
                                        )
                                      : Text(
                                          '↑',
                                          style: TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w700,
                                            color: canSend
                                                ? c.onBrand
                                                : c.textTertiary,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ReplyBar extends StatelessWidget {
  const _ReplyBar({required this.reply, required this.onCancel});

  final ReplyTarget reply;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 4, 6),
      child: Row(
        children: [
          Container(
            width: 2,
            height: 24,
            decoration: BoxDecoration(
              color: c.brand,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reply.fromUser ? '回复你的消息' : '回复管家',
                  style: TextStyle(fontSize: 10, color: c.textTertiary),
                ),
                Text(
                  reply.text.split('\n').join(' '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: c.textSecondary),
                ),
              ],
            ),
          ),
          Pressable(
            scaleDown: 0.9,
            onTap: onCancel,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Text(
                '×',
                style: TextStyle(fontSize: 16, color: c.textTertiary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 待发送附件：图片显示 56dp 缩略图，其它显示文件名片段；右上角 × 移除。
class _PendingThumb extends StatelessWidget {
  const _PendingThumb({required this.item, required this.onRemove});

  final OutgoingAttachment item;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final fallback = Container(
      color: c.bgTertiary,
      alignment: Alignment.center,
      child: Text(
        item.name.length > 6
            ? item.name.substring(item.name.length - 6)
            : item.name,
        maxLines: 1,
        style: TextStyle(fontSize: 9, color: c.textTertiary),
      ),
    );
    final isImage = item.mime.startsWith('image/');
    return SizedBox(
      width: 56,
      height: 56,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: isImage
                  ? Image.memory(
                      item.bytes,
                      width: 56,
                      height: 56,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => fallback,
                    )
                  : fallback,
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onRemove,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Text(
                    '×',
                    style: TextStyle(
                      fontSize: 11,
                      height: 1,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 生成中排队待发的消息：一条一行，可删（对齐原生 QueuedStrip）。
class _QueuedStrip extends StatelessWidget {
  const _QueuedStrip({required this.items, required this.onRemove});

  final List<QueuedTurn> items;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 6, 22, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '接下来 ${items.length} 条',
            style: TextStyle(fontSize: 11, color: c.textTertiary),
          ),
          const SizedBox(height: 3),
          for (final item in items)
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: c.textSecondary),
                  ),
                ),
                Pressable(
                  scaleDown: 0.9,
                  onTap: () => onRemove(item.id),
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: Center(
                      child: Text(
                        '×',
                        style: TextStyle(fontSize: 15, color: c.textTertiary),
                      ),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// 「+」弹出的毛玻璃菜单：图片 / 文件。
class _ComposerGlass extends StatelessWidget {
  const _ComposerGlass({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final top = c.isDark
        ? const Color(0xFF1C1C23).withValues(alpha: 0.94)
        : Colors.white.withValues(alpha: 0.94);
    final bottom = c.isDark
        ? const Color(0xFF16161C).withValues(alpha: 0.88)
        : Colors.white.withValues(alpha: 0.88);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [top, bottom],
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: c.isDark
                    ? Colors.white.withValues(alpha: 0.12)
                    : Colors.white.withValues(alpha: 0.85),
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _ComposerIconButton extends StatelessWidget {
  const _ComposerIconButton({required this.child, this.size = 40});

  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.bgTertiary, shape: BoxShape.circle),
      child: Center(child: child),
    );
  }
}

/// 相机：项目图标集里没有 camera.svg，这里按同一线宽手绘。
class _MicGlyph extends StatelessWidget {
  const _MicGlyph({required this.color, this.size = 20});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size.square(size), painter: _MicPainter(color));
  }
}

class _MicPainter extends CustomPainter {
  _MicPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.09
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(s * 0.36, s * 0.08, s * 0.28, s * 0.48),
        Radius.circular(s * 0.14),
      ),
      p,
    );
    final cradle = Path()
      ..moveTo(s * 0.24, s * 0.46)
      ..cubicTo(s * 0.24, s * 0.68, s * 0.36, s * 0.76, s * 0.50, s * 0.76)
      ..cubicTo(s * 0.64, s * 0.76, s * 0.76, s * 0.68, s * 0.76, s * 0.46);
    canvas.drawPath(cradle, p);
    canvas.drawLine(Offset(s * 0.5, s * 0.76), Offset(s * 0.5, s * 0.90), p);
    canvas.drawLine(Offset(s * 0.38, s * 0.90), Offset(s * 0.62, s * 0.90), p);
  }

  @override
  bool shouldRepaint(covariant _MicPainter old) => old.color != color;
}

class _InlineBrowserCard extends ConsumerWidget {
  const _InlineBrowserCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(browserProvider);
    // 原生端过程卡下面只要浏览器在跑就显示小窗，不等第一帧。
    if (!state.visible) return const SizedBox.shrink();
    final c = context.octop;
    final label = _browserCardLabel(state);
    final hint =
        state.error ??
        (state.url.trim().isEmpty || state.url.startsWith('about:blank')
            ? '正在打开页面…'
            : '正在加载 ${_browserHost(state.url)}…');
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Pressable(
        onTap: () => context.push('/browser'),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: c.bgElevated.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: state.error != null ? c.danger : c.brand,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        '浏览器 · $label',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      '点开',
                      style: TextStyle(fontSize: 10, color: c.textTertiary),
                    ),
                    Text(
                      '›',
                      style: TextStyle(fontSize: 13, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  height: 150,
                  color: Colors.black,
                  child: state.frame != null
                      ? Image.memory(
                          state.frame!,
                          width: double.infinity,
                          height: 150,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          filterQuality: FilterQuality.low,
                        )
                      : Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(
                              hint,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11,
                                color: c.textSecondary,
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 浏览器卡片标题：错误 → 活动标签页 → 域名 → 状态（对齐原生）。
String _browserCardLabel(BrowserState state) {
  final error = state.error;
  if (error != null) return error;
  for (final tab in state.tabs) {
    if (tab.active && tab.title.trim().isNotEmpty) return tab.title.trim();
  }
  final host = _browserHost(state.url);
  if (host.trim().isNotEmpty) return host;
  return state.status;
}
