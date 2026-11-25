import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/system/native_phone.dart';
import '../../core/system/native_pip.dart';
import '../../core/theme/octop_theme.dart';
import '../../widgets/glass.dart';

/// 虚拟屏小窗：原生 Texture 送帧，Flutter 画窗并把点按/滑动回注。
class PhonePipHost extends StatefulWidget {
  const PhonePipHost({super.key});

  @override
  State<PhonePipHost> createState() => _PhonePipHostState();
}

class _PhonePipHostState extends State<PhonePipHost> {
  int? _textureId;
  String _state = 'stopped';
  Timer? _poll;
  bool _closed = false;
  bool _expanded = false;
  double _left = 0;
  double _top = 0;
  bool _positioned = false;

  final List<({double x, double y})> _points = [];
  DateTime? _downTime;

  @override
  void initState() {
    super.initState();
    _init();
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  Future<void> _init() async {
    final id = await NativePip.textureId();
    if (!mounted) return;
    setState(() => _textureId = id);
    await _refresh();
  }

  Future<void> _refresh() async {
    final status = await NativePhone.status();
    if (!mounted) return;
    if (status.state == 'ready' && _state != 'ready') {
      setState(() {
        _closed = false;
      });
    }
    setState(() => _state = status.state);
  }

  @override
  void dispose() {
    _poll?.cancel();
    NativePip.release();
    super.dispose();
  }

  bool get _active => _state == 'ready' || _state == 'starting';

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

    return Positioned(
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
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 7, 4, 5),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: _state == 'ready' ? c.success : c.warningText,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _state == 'ready' ? '虚拟屏' : '正在启动…',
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
                child: GestureDetector(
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
