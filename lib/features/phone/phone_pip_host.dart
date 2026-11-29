import 'dart:async';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/system/native_phone.dart';
import '../../core/system/native_pip.dart';
import '../../core/theme/octop_theme.dart';
import '../../widgets/glass.dart';

/// 原生补充诊断通道：会话状态 + 有没有收到过第一帧。
const _phoneExt = MethodChannel('octop/phone_ext');

/// 虚拟屏小窗：原生 Texture 送帧，Flutter 画窗并把点按/滑动回注。
class PhonePipHost extends StatefulWidget {
  const PhonePipHost({super.key});

  @override
  State<PhonePipHost> createState() => _PhonePipHostState();
}

class _PhonePipHostState extends State<PhonePipHost> {
  static const Duration _firstFrameTimeout = Duration(seconds: 3);

  int? _textureId;
  String _state = 'stopped';
  String _detail = '';
  Timer? _poll;
  bool _closed = false;
  bool _expanded = false;
  bool _dragging = false;
  double _left = 0;
  double _top = 0;
  bool _positioned = false;

  /// ready 之后是否真的收到过一帧；收不到时显示诊断面板。
  bool _frameSeen = false;
  bool _hasDisplay = false;
  bool _diagnosisSupported = true;
  bool _restarting = false;
  DateTime? _readyAt;

  final List<({double x, double y})> _points = [];
  DateTime? _downTime;

  @override
  void initState() {
    super.initState();
    _init();
    _poll = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
  }

  Future<void> _init() async {
    final id = await NativePip.textureId();
    if (!mounted) return;
    setState(() => _textureId = id);
    await _refresh();
  }

  Future<void> _refresh() async {
    PhoneStatus status;
    try {
      status = await NativePhone.status();
    } catch (_) {
      return;
    }
    if (!mounted) return;
    final wasReady = _state == 'ready';

    Map<String, dynamic>? info;
    if (status.state == 'ready') {
      if (!wasReady) {
        _readyAt = DateTime.now();
        _frameSeen = false;
      }
      info = await _screenInfo();
    } else {
      _readyAt = null;
    }
    if (!mounted) return;

    var frameSeen = _frameSeen;
    var hasDisplay = _hasDisplay;
    var supported = _diagnosisSupported;
    if (status.state != 'ready') {
      frameSeen = false;
      hasDisplay = false;
    }
    if (info == null) {
      supported = false;
    } else {
      supported = true;
      if (info['frameAvailable'] == true) frameSeen = true;
      final w = info['displayWidth'];
      if (w is num) hasDisplay = w > 0;
    }

    setState(() {
      if (status.state == 'ready' && !wasReady) _closed = false;
      _state = status.state;
      if (info != null && info.isNotEmpty) {
        _detail = '${info['detail'] ?? ''}';
      }
      _frameSeen = frameSeen;
      _hasDisplay = hasDisplay;
      _diagnosisSupported = supported;
    });
  }

  Future<Map<String, dynamic>?> _screenInfo() async {
    try {
      return await _phoneExt.invokeMapMethod<String, dynamic>(
        'phoneExt.screenInfo',
      );
    } on MissingPluginException {
      return null;
    } catch (_) {
      // 临时读不到就当这一轮没有新信息，别把诊断永久关掉。
      return const {};
    }
  }

  Future<void> _restartScreen() async {
    if (_restarting) return;
    setState(() {
      _restarting = true;
      _frameSeen = false;
      _readyAt = DateTime.now();
    });
    var ok = false;
    try {
      ok = await _phoneExt.invokeMethod<bool>('phoneExt.restartScreen') ??
          false;
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _restarting = false;
      _frameSeen = false;
      _hasDisplay = false;
      _readyAt = DateTime.now();
    });
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('重启虚拟屏失败，先检查无线调试 / 无障碍')),
      );
    }
    await _refresh();
  }

  @override
  void dispose() {
    _poll?.cancel();
    NativePip.release();
    super.dispose();
  }

  bool get _active => _state == 'ready' || _state == 'starting';

  /// ready 满 3 秒还没看到首帧：不是还在启动，而是真的没画面。
  bool get _waitingFirstFrame {
    final at = _readyAt;
    if (_state != 'ready' ||
        _frameSeen ||
        _restarting ||
        !_diagnosisSupported ||
        at == null) {
      return false;
    }
    return DateTime.now().difference(at) >= _firstFrameTimeout;
  }

  bool get _waitingShort {
    final at = _readyAt;
    return _state == 'ready' &&
        !_frameSeen &&
        !_restarting &&
        at != null &&
        DateTime.now().difference(at) < _firstFrameTimeout;
  }

  void _snapToEdge(Size screen, double width) {
    final maxLeft = (screen.width - width).clamp(0.0, screen.width);
    final center = _left + width / 2;
    final target = center < screen.width / 2
        ? 12.0
        : (maxLeft - 12).clamp(0.0, maxLeft);
    setState(() {
      _dragging = false;
      _left = target;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_active || _textureId == null) return const SizedBox.shrink();
    final c = context.octop;
    final screen = MediaQuery.sizeOf(context);
    final width = _expanded ? screen.width * 0.82 : 168.0;
    final height = width * 1.85;
    if (!_positioned) {
      _left = screen.width - width - 14;
      _top = screen.height - height - 150;
      _positioned = true;
    }
    _left = _left.clamp(0.0, (screen.width - width).clamp(0.0, screen.width));
    _top = _top.clamp(
      0.0,
      (screen.height - height - 80).clamp(0.0, screen.height),
    );

    if (_closed) {
      return Positioned(
        right: 14,
        bottom: 150,
        child: Pressable(
          onTap: () => setState(() => _closed = false),
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: c.bgElevated.withValues(alpha: 0.92),
              shape: BoxShape.circle,
              border: Border.all(color: c.borderPrimary),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 12,
                ),
              ],
            ),
            child: Icon(Icons.smartphone, size: 20, color: c.brand),
          ),
        ),
      );
    }

    final noFrame = _waitingFirstFrame;
    final headline = _restarting
        ? '正在重启…'
        : noFrame
        ? '虚拟屏没有画面'
        : _state == 'ready'
        ? '虚拟屏'
        : '正在启动…';
    final dotColor = _restarting || noFrame
        ? c.danger
        : _state == 'ready'
        ? c.success
        : c.warningText;

    return AnimatedPositioned(
      duration: _dragging ? Duration.zero : const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      left: _left,
      top: _top,
      child: Container(
        width: width,
        decoration: BoxDecoration(
          color: c.bgElevated,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.borderPrimary),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.20),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onPanStart: (_) => setState(() => _dragging = true),
              onPanUpdate: (d) {
                setState(() {
                  _left = (_left + d.delta.dx).clamp(
                    0.0,
                    screen.width - width,
                  );
                  _top = (_top + d.delta.dy).clamp(
                    0.0,
                    screen.height - height - 80,
                  );
                });
              },
              onPanEnd: (_) => _snapToEdge(screen, width),
              onPanCancel: () => setState(() => _dragging = false),
              // 双击标题栏：回到对话页（小窗只在对话页出现，也方便从别的 tab 回来）
              onDoubleTap: () {
                setState(() => _closed = false);
                context.go('/threads');
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 7, 4, 5),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        headline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                    Pressable(
                      onTap: () => setState(() => _expanded = !_expanded),
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: Icon(
                          _expanded
                              ? Icons.fullscreen_exit
                              : Icons.fullscreen,
                          size: 14,
                          color: c.textTertiary,
                        ),
                      ),
                    ),
                    Pressable(
                      onTap: () => setState(() => _closed = true),
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: Icon(
                          Icons.close,
                          size: 14,
                          color: c.textTertiary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(16),
              ),
              child: SizedBox(
                width: width,
                height: height,
                child: _restarting
                    ? _RestartingPanel(color: c.textSecondary)
                    : noFrame
                    ? _NoFramePanel(
                        reason: !_hasDisplay
                            ? '虚拟屏会话没有建立，检查无线调试 / 无障碍'
                            : _detail.trim().isEmpty
                            ? '检查无线调试 / 无障碍'
                            : _detail,
                        onRestart: _restartScreen,
                        onBackToChat: () => context.go('/threads'),
                      )
                    : GestureDetector(
                        onTapUp: (d) {
                          final box = context.findRenderObject();
                          if (box is! RenderBox) return;
                          final at = d.localPosition;
                          NativePip.tap(
                            (at.dx / width).clamp(0.0, 1.0),
                            (at.dy / height).clamp(0.0, 1.0),
                          );
                        },
                        onPanStart: (d) {
                          _points.clear();
                          _downTime = DateTime.now();
                          final at = d.localPosition;
                          _points.add((
                            x: (at.dx / width).clamp(0.0, 1.0),
                            y: (at.dy / height).clamp(0.0, 1.0),
                          ));
                        },
                        onPanUpdate: (d) {
                          final at = d.localPosition;
                          _points.add((
                            x: (at.dx / width).clamp(0.0, 1.0),
                            y: (at.dy / height).clamp(0.0, 1.0),
                          ));
                        },
                        onPanEnd: (_) {
                          if (_points.length < 2) return;
                          final elapsed = DateTime.now()
                              .difference(_downTime ?? DateTime.now())
                              .inMilliseconds
                              .clamp(120, 900);
                          NativePip.swipe(List.of(_points), elapsed);
                          _points.clear();
                        },
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Texture(textureId: _textureId!),
                            if (_waitingShort)
                              const Positioned.fill(
                                child: IgnorePointer(
                                  child: Center(
                                    child: Text(
                                      '等待画面…',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.white60,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            Positioned(
                              left: 6,
                              bottom: 6,
                              child: Pressable(
                                onTap: NativePip.back,
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.42),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.arrow_back,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                ),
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
    );
  }
}

/// ready 了 3 秒还没第一帧：明确告诉用户查无线调试 / 无障碍，并给一键重启。
class _NoFramePanel extends StatelessWidget {
  const _NoFramePanel({
    required this.reason,
    required this.onRestart,
    required this.onBackToChat,
  });

  final String reason;
  final VoidCallback onRestart;
  final VoidCallback onBackToChat;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return ColoredBox(
      color: Colors.black,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 22, color: c.warningText),
            const SizedBox(height: 8),
            const Text(
              '虚拟屏没有画面',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.white),
            ),
            const SizedBox(height: 4),
            Text(
              reason,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: Colors.white70),
            ),
            const SizedBox(height: 12),
            Pressable(
              onTap: onRestart,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  '重启画面',
                  style: TextStyle(fontSize: 11, color: Colors.white),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Pressable(
              onTap: onBackToChat,
              child: const Text(
                '回到对话',
                style: TextStyle(fontSize: 10, color: Colors.white60),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RestartingPanel extends StatelessWidget {
  const _RestartingPanel({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white70,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '正在重启画面…',
              style: TextStyle(fontSize: 10, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
