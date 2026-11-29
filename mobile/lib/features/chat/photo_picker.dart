import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/system/native_media.dart';
import '../../core/theme/octop_theme.dart';
import '../../core/theme/octop_tokens.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/octop_icons.dart';

/// 附件面板完成后的产物：原图字节 + 原始文件名 / MIME。
class PickedPhoto {
  const PickedPhoto({
    required this.name,
    required this.mime,
    required this.bytes,
  });

  final String name;
  final String mime;
  final Uint8List bytes;
}

/// 附件面板里除了「发送照片」之外的两种动作。
enum ComposerMediaAction { camera, file }

/// 输入框上方的内联附件面板。
///
/// [t] 0 = 半屏（三卡 + 最近照片），1 = 全屏相册；
/// [out] 0 = 输入框/三卡完全可见，1 = 已滑出。
class ComposerMediaPanel extends StatefulWidget {
  const ComposerMediaPanel({
    super.key,
    required this.maxCount,
    required this.t,
    required this.out,
    required this.mediaTop,
    required this.expanded,
    required this.onDragStart,
    required this.onDrag,
    required this.onDragEnd,
    required this.onCollapse,
    required this.onClose,
    required this.onExpand,
    required this.onCamera,
    required this.onFile,
    required this.onSend,
  });

  final int maxCount;
  final double t;
  final double out;
  final double mediaTop;
  final bool expanded;
  final VoidCallback onDragStart;
  final ValueChanged<double> onDrag;
  final ValueChanged<double> onDragEnd;
  final VoidCallback onCollapse;
  final VoidCallback onClose;
  final VoidCallback onExpand;
  final VoidCallback onCamera;
  final VoidCallback onFile;
  final ValueChanged<List<PickedPhoto>> onSend;

  @override
  State<ComposerMediaPanel> createState() => _ComposerMediaPanelState();
}

class _ComposerMediaPanelState extends State<ComposerMediaPanel> {
  static const int _pageSize = 30;
  static const Color _darkBg = Color(0xFF1C1C1E);
  static const Color _lightBg = Color(0xF2FFFFFF);
  static const Color _pill = Color(0xFF2C2C2E);
  static const Color _darkText = Color(0xFF111827);

  final ScrollController _gridScroll = ScrollController();
  final List<GalleryImage> _selected = [];
  List<GalleryImage> _images = const [];
  List<GalleryBucket> _buckets = const [];
  int? _bucketId;
  bool _bucketsOpen = false;
  bool _bucketsLoading = false;
  bool _loading = true;
  bool _denied = false;
  bool _loadingMore = false;
  bool _hasMore = true;
  bool _finishing = false;
  bool _stagger = true;
  Timer? _staggerTimer;
  String? _hint;
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    _gridScroll.addListener(_onGridScroll);
    _loadFirst();
  }

  @override
  void dispose() {
    _staggerTimer?.cancel();
    _hintTimer?.cancel();
    _gridScroll.removeListener(_onGridScroll);
    _gridScroll.dispose();
    super.dispose();
  }

  void _onGridScroll() {
    if (!_gridScroll.hasClients) return;
    if (_gridScroll.position.extentAfter < 400) _loadMore();
  }

  Future<bool> _ensurePermission() async {
    var granted = false;
    try {
      granted = await NativeMedia.hasPermission();
      if (!granted) granted = await NativeMedia.requestPermission();
    } catch (_) {
      granted = false;
    }
    return granted;
  }

  Future<void> _loadFirst() async {
    setState(() {
      _loading = true;
      _denied = false;
      _loadingMore = false;
      _hasMore = true;
      _images = const [];
    });
    final granted = await _ensurePermission();
    if (!mounted) return;
    if (!granted) {
      setState(() {
        _loading = false;
        _denied = true;
        _hasMore = false;
      });
      return;
    }
    List<GalleryImage> page = const [];
    try {
      page = await NativeMedia.recent(
        limit: _pageSize,
        offset: 0,
        bucketId: _bucketId,
      );
    } catch (_) {
      page = const [];
    }
    if (!mounted) return;
    _staggerTimer?.cancel();
    setState(() {
      _images = page;
      _loading = false;
      _stagger = true;
      _hasMore = page.length >= _pageSize;
    });
    _staggerTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _stagger = false);
    });
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || _denied || !_hasMore) return;
    _loadingMore = true;
    if (mounted) setState(() {});
    List<GalleryImage> page = const [];
    try {
      page = await NativeMedia.recent(
        limit: _pageSize,
        offset: _images.length,
        bucketId: _bucketId,
      );
    } catch (_) {
      page = const [];
    }
    if (!mounted) return;
    setState(() {
      _images = [..._images, ...page];
      _hasMore = page.length >= _pageSize;
      _loadingMore = false;
    });
  }

  Future<void> _loadBuckets() async {
    if (_bucketsLoading) return;
    setState(() => _bucketsLoading = true);
    List<GalleryBucket> buckets = const [];
    try {
      buckets = await NativeMedia.buckets();
    } catch (_) {
      buckets = const [];
    }
    if (!mounted) return;
    setState(() {
      _buckets = buckets;
      _bucketsLoading = false;
    });
  }

  void _toggleBuckets() {
    final open = !_bucketsOpen;
    setState(() => _bucketsOpen = open);
    if (open && _buckets.isEmpty && !_bucketsLoading) {
      _loadBuckets();
    }
  }

  void _selectBucket(int? bucketId) {
    if (_bucketId == bucketId) {
      setState(() => _bucketsOpen = false);
      return;
    }
    setState(() {
      _bucketsOpen = false;
      _bucketId = bucketId;
      _selected.clear();
    });
    _loadFirst();
  }

  String get _bucketName {
    final id = _bucketId;
    if (id == null) return '最近项目';
    for (final bucket in _buckets) {
      if (bucket.id == id) return bucket.name;
    }
    return '最近项目';
  }

  int get _recentCount {
    var total = 0;
    for (final bucket in _buckets) {
      total += bucket.count;
    }
    return total;
  }

  Uint8List? get _recentThumb {
    if (_images.isNotEmpty && _images.first.thumb != null) {
      return _images.first.thumb;
    }
    for (final bucket in _buckets) {
      if (bucket.thumb != null) return bucket.thumb;
    }
    return null;
  }

  void _showHint(String text) {
    _hintTimer?.cancel();
    setState(() => _hint = text);
    _hintTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _hint = null);
    });
  }

  void _toggle(GalleryImage image) {
    final index = _selected.indexWhere((e) => e.id == image.id);
    if (index >= 0) {
      setState(() => _selected.removeAt(index));
      return;
    }
    if (_selected.length >= widget.maxCount) {
      _showHint('最多选 ${widget.maxCount} 张');
      return;
    }
    setState(() => _selected.add(image));
  }

  Future<void> _finish() async {
    if (_selected.isEmpty || _finishing) return;
    setState(() => _finishing = true);
    final out = <PickedPhoto>[];
    for (final image in List<GalleryImage>.from(_selected)) {
      Uint8List? bytes;
      try {
        bytes = await NativeMedia.imageBytes(image.id);
      } catch (_) {
        bytes = null;
      }
      if (bytes == null || bytes.isEmpty) continue;
      var name = image.name.trim();
      if (name.isEmpty) name = 'photo_${image.id}.jpg';
      final mime = image.mime.trim().isEmpty ? 'image/jpeg' : image.mime;
      out.add(PickedPhoto(name: name, mime: mime, bytes: bytes));
    }
    if (!mounted) return;
    if (out.isEmpty) {
      setState(() => _finishing = false);
      _showHint('照片读取失败，请重试');
      return;
    }
    widget.onSend(out);
  }

  bool _onOverscroll(OverscrollNotification notification) {
    if (widget.expanded &&
        notification.overscroll < 0 &&
        _gridScroll.hasClients &&
        _gridScroll.position.pixels <= 0) {
      widget.onCollapse();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final t = widget.t;
    final out = widget.out;
    final radius = 24.0 * (1 - t);
    final bg = Color.lerp(_lightBg, _darkBg, t)!;
    final gridTop = ui.lerpDouble(128, widget.mediaTop + 58, t)!;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final count = _bucketsOpen ? 0 : _selected.length;
    final sendBottom = 8 + safeBottom;
    final gridBottom = (count > 0 ? 54 : 0) + safeBottom;

    return ClipRRect(
      borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 30, sigmaY: 30),
        child: ColoredBox(
          color: bg,
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.only(top: gridTop, bottom: gridBottom),
                  child: _imageArea(c),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                top: 12,
                child: IgnorePointer(
                  ignoring: out > 0.5,
                  child: Opacity(
                    opacity: (1 - out).clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset(0, -40 * out),
                      child: _cards(c),
                    ),
                  ),
                ),
              ),
              _bucketLayer(c),
              if (t > 0.01) _headerLayer(c),
              _hintLayer(gridBottom),
              Positioned(
                left: 0,
                right: 0,
                bottom: sendBottom,
                child: _sendBar(c, count),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _imageArea(OctopColors c) {
    final content = NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is OverscrollNotification) {
          return _onOverscroll(notification);
        }
        return false;
      },
      child: _content(c),
    );
    if (widget.expanded) return content;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) => widget.onDragStart(),
      onVerticalDragUpdate: (details) => widget.onDrag(details.delta.dy),
      onVerticalDragEnd: (details) =>
          widget.onDragEnd(details.primaryVelocity ?? 0),
      child: content,
    );
  }

  Widget _content(OctopColors c) {
    final fgStrong = Color.lerp(_darkText, Colors.white, widget.t)!;
    final fgMuted = Color.lerp(
      const Color(0xFF6B7280),
      Colors.white70,
      widget.t,
    )!;
    if (_loading) {
      return _fill(CircularProgressIndicator(strokeWidth: 2, color: fgMuted));
    }
    if (_denied) {
      return _fill(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            OctopIcon('image', size: 40, color: fgMuted),
            const SizedBox(height: 14),
            Text(
              '没有访问相册的权限',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: fgStrong,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '请在系统设置中允许 Octop 访问照片',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: fgMuted),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _DarkButton(
                  label: '重新授权',
                  filled: true,
                  color: c.brand,
                  onTap: _loadFirst,
                ),
                const SizedBox(width: 10),
                _DarkButton(
                  label: '关闭',
                  filled: false,
                  color: c.brand,
                  onTap: widget.onClose,
                  textColor: fgStrong,
                  borderColor: fgMuted.withValues(alpha: 0.35),
                ),
              ],
            ),
          ],
        ),
      );
    }
    if (_images.isEmpty) {
      return _fill(
        Text('相册里还没有照片', style: TextStyle(fontSize: 13, color: fgMuted)),
      );
    }
    final cellRadius = 12.0 - 10.0 * widget.t;
    return CustomScrollView(
      controller: _gridScroll,
      physics: widget.expanded
          ? const AlwaysScrollableScrollPhysics()
          : const NeverScrollableScrollPhysics(),
      slivers: [
        SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 2,
            crossAxisSpacing: 2,
          ),
          delegate: SliverChildBuilderDelegate((context, index) {
            final image = _images[index];
            return _StaggerIn(
              index: index,
              animate: _stagger,
              child: _PhotoCell(
                image: image,
                selected: _selected.any((e) => e.id == image.id),
                brand: c.brand,
                radius: cellRadius,
                onTap: () => _toggle(image),
              ),
            );
          }, childCount: _images.length),
        ),
        if (_loadingMore)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: fgMuted,
                  ),
                ),
              ),
            ),
          )
        else
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
      ],
    );
  }

  Widget _fill(Widget child) {
    return CustomScrollView(
      controller: _gridScroll,
      physics: widget.expanded
          ? const AlwaysScrollableScrollPhysics()
          : const NeverScrollableScrollPhysics(),
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: child,
            ),
          ),
        ),
      ],
    );
  }

  Widget _cards(OctopColors c) {
    return Row(
      children: [
        Expanded(
          child: _StaggerIn(
            index: 0,
            stepMs: 40,
            maxDelayMs: 120,
            animate: true,
            child: _MediaCard(
              icon: const CameraGlyph(color: _darkText, size: 20),
              title: '相机',
              onTap: widget.onCamera,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StaggerIn(
            index: 1,
            stepMs: 40,
            maxDelayMs: 120,
            animate: true,
            child: _MediaCard(
              icon: const OctopIcon('image', size: 20, color: _darkText),
              title: '相册',
              onTap: widget.onExpand,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StaggerIn(
            index: 2,
            stepMs: 40,
            maxDelayMs: 120,
            animate: true,
            child: _MediaCard(
              icon: const OctopIcon('file', size: 20, color: _darkText),
              title: '文件',
              onTap: widget.onFile,
            ),
          ),
        ),
      ],
    );
  }

  Widget _headerLayer(OctopColors c) {
    final t = widget.t;
    return Positioned(
      left: 16,
      right: 16,
      top: widget.mediaTop * t + 10,
      child: IgnorePointer(
        ignoring: t < 0.1,
        child: Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: SizedBox(
            height: 40,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onClose,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: _pill,
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Text(
                          '×',
                          style: TextStyle(
                            fontSize: 20,
                            height: 1,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _toggleBuckets,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: _pill,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _bucketName,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 5),
                        AnimatedRotation(
                          turns: _bucketsOpen ? 0.5 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: Transform.rotate(
                            angle: 1.5708,
                            child: const OctopIcon(
                              'chevron-right',
                              size: 13,
                              color: Colors.white70,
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
        ),
      ),
    );
  }

  Widget _bucketLayer(OctopColors c) {
    final top = widget.mediaTop * widget.t + 58;
    return Positioned(
      left: 0,
      right: 0,
      top: top,
      bottom: 0,
      child: IgnorePointer(
        ignoring: !_bucketsOpen,
        child: AnimatedSlide(
          offset: _bucketsOpen ? Offset.zero : const Offset(0, -0.04),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: _bucketsOpen ? 1 : 0,
            duration: const Duration(milliseconds: 180),
            child: ColoredBox(color: _darkBg, child: _bucketList(c)),
          ),
        ),
      ),
    );
  }

  Widget _bucketList(OctopColors c) {
    if (_bucketsLoading) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Colors.white70,
          ),
        ),
      );
    }
    return ListView(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      children: [
        _BucketRow(
          name: '最近项目',
          count: _recentCount > 0 ? _recentCount : _images.length,
          thumb: _recentThumb,
          selected: _bucketId == null,
          brand: c.brand,
          onTap: () => _selectBucket(null),
        ),
        for (final bucket in _buckets)
          _BucketRow(
            name: bucket.name,
            count: bucket.count,
            thumb: bucket.thumb,
            selected: _bucketId == bucket.id,
            brand: c.brand,
            onTap: () => _selectBucket(bucket.id),
          ),
      ],
    );
  }

  Widget _hintLayer(double gridBottom) {
    final hint = _hint;
    return Positioned(
      left: 24,
      right: 24,
      bottom: gridBottom + 16,
      child: IgnorePointer(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: hint == null
              ? const SizedBox.shrink()
              : Container(
                  key: ValueKey(hint),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    hint,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: Colors.white),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _sendBar(OctopColors c, int count) {
    final visible = count > 0;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSlide(
        offset: visible ? Offset.zero : const Offset(0, 1),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: visible && !_finishing ? _finish : null,
              child: Container(
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.brand,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: _finishing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: Tween(
                              begin: 0.85,
                              end: 1.0,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        child: Text(
                          '发送 $count',
                          key: ValueKey(count),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MediaCard extends StatelessWidget {
  const _MediaCard({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final Widget icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scaleDown: 0.96,
      onTap: onTap,
      child: Container(
        height: 104,
        decoration: BoxDecoration(
          color: const Color(0xFFF0F0F2),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.black.withValues(alpha: 0.05)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFFE3E3E7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(child: icon),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: _ComposerMediaPanelState._darkText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 缩略图 / 卡片的分批淡入 + 轻微放大；只在面板打开时播放一次。
class _StaggerIn extends StatefulWidget {
  const _StaggerIn({
    required this.index,
    required this.animate,
    required this.child,
    this.stepMs = 20,
    this.maxDelayMs = 300,
  });

  final int index;
  final bool animate;
  final Widget child;
  final int stepMs;
  final int maxDelayMs;

  @override
  State<_StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<_StaggerIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
  );
  late final Animation<double> _scale = Tween(
    begin: 0.96,
    end: 1.0,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      final raw = widget.index * widget.stepMs;
      final delay = raw > widget.maxDelayMs ? widget.maxDelayMs : raw;
      _timer = Timer(Duration(milliseconds: delay), () {
        if (mounted) _controller.forward();
      });
    } else {
      _controller.value = 1;
    }
  }

  @override
  void didUpdateWidget(covariant _StaggerIn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.animate && oldWidget.animate) {
      _timer?.cancel();
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}

class _PhotoCell extends StatelessWidget {
  const _PhotoCell({
    required this.image,
    required this.selected,
    required this.brand,
    required this.radius,
    required this.onTap,
  });

  final GalleryImage image;
  final bool selected;
  final Color brand;
  final double radius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: image.thumb != null
                ? Image.memory(
                    image.thumb!,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => const _ThumbFallback(),
                  )
                : const _ThumbFallback(),
          ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(
              color: selected
                  ? brand.withValues(alpha: 0.18)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: selected ? brand : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          Positioned(
            top: 6,
            right: 6,
            child: AnimatedScale(
              scale: selected ? 1.0 : 0.8,
              duration: const Duration(milliseconds: 200),
              curve: selected ? Curves.elasticOut : Curves.easeInCubic,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: selected
                      ? brand
                      : Colors.black.withValues(alpha: 0.28),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected
                        ? Colors.transparent
                        : Colors.white.withValues(alpha: 0.9),
                    width: selected ? 0 : 1.5,
                  ),
                ),
                child: AnimatedOpacity(
                  opacity: selected ? 1 : 0,
                  duration: const Duration(milliseconds: 140),
                  child: const Center(
                    child: Text(
                      '✓',
                      style: TextStyle(
                        fontSize: 14,
                        height: 1,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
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

class _BucketRow extends StatelessWidget {
  const _BucketRow({
    required this.name,
    required this.count,
    required this.thumb,
    required this.selected,
    required this.brand,
    required this.onTap,
  });

  final String name;
  final int count;
  final Uint8List? thumb;
  final bool selected;
  final Color brand;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fallback = const ColoredBox(
      color: Color(0xFF2C2C2E),
      child: Center(child: OctopIcon('image', size: 18, color: Colors.white38)),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        height: 64,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: thumb != null
                      ? Image.memory(
                          thumb!,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => fallback,
                        )
                      : fallback,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, color: Colors.white),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$count 张',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white54,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Text(
                  '✓',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: brand,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThumbFallback extends StatelessWidget {
  const _ThumbFallback();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Color(0xFF1A1A20),
      child: Center(child: OctopIcon('image', size: 20, color: Colors.white24)),
    );
  }
}

class _DarkButton extends StatelessWidget {
  const _DarkButton({
    required this.label,
    required this.filled,
    required this.color,
    required this.onTap,
    this.textColor = Colors.white70,
    this.borderColor = const Color(0x38FFFFFF),
  });

  final String label;
  final bool filled;
  final Color color;
  final VoidCallback onTap;
  final Color textColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        decoration: BoxDecoration(
          color: filled ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: filled ? null : Border.all(color: borderColor),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: filled ? Colors.white : textColor,
          ),
        ),
      ),
    );
  }
}

/// 相机：项目图标集里没有 camera.svg，这里按同一线宽手绘。
class CameraGlyph extends StatelessWidget {
  const CameraGlyph({super.key, required this.color, this.size = 20});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size.square(size), painter: _CameraPainter(color));
  }
}

class _CameraPainter extends CustomPainter {
  _CameraPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.085
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(s * 0.08, s * 0.28, s * 0.84, s * 0.56),
        Radius.circular(s * 0.15),
      ),
      p,
    );
    final bump = Path()
      ..moveTo(s * 0.30, s * 0.28)
      ..lineTo(s * 0.38, s * 0.16)
      ..lineTo(s * 0.62, s * 0.16)
      ..lineTo(s * 0.70, s * 0.28);
    canvas.drawPath(bump, p);
    canvas.drawCircle(Offset(s * 0.5, s * 0.56), s * 0.15, p);
  }

  @override
  bool shouldRepaint(covariant _CameraPainter old) => old.color != color;
}
