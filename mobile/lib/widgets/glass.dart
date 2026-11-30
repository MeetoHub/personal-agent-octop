import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/theme/octop_theme.dart';

/// 知识库等卡片按序号取一个稳定的柔和高亮色。
const List<Color> _folderTints = [
  Color(0xFF4C8DFF),
  Color(0xFF9B7BFF),
  Color(0xFFF2994A),
  Color(0xFF2FBF9B),
  Color(0xFFE86A8A),
  Color(0xFF3AA6C9),
];

Color folderTint(int index) => _folderTints[index % _folderTints.length];

/// 全屏柔和渐变底。浅色蓝→紫→暖橙，暗色深蓝→紫黑。
class AuroraBackground extends StatelessWidget {
  const AuroraBackground({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final dark = context.octop.isDark;
    final base = dark
        ? const [Color(0xFF0B1020), Color(0xFF121024), Color(0xFF1A1118)]
        : const [Color(0xFFEFF5FF), Color(0xFFF6F2FF), Color(0xFFFFF2E9)];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: base,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(painter: _AuroraPainter(dark)),
          if (child != null) child!,
        ],
      ),
    );
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter(this.dark);

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final base = dark
        ? const [Color(0xFF0B1020), Color(0xFF121024), Color(0xFF1A1118)]
        : const [Color(0xFFEFF5FF), Color(0xFFF6F2FF), Color(0xFFFFF2E9)];
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(size.width, size.height),
        base,
      );
    canvas.drawRect(rect, paint);

    void blob(Color color, double cx, double cy, double radius) {
      final center = Offset(size.width * cx, size.height * cy);
      final r = size.width * radius;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..shader = ui.Gradient.radial(
            center,
            r,
            [color, Colors.transparent],
          ),
      );
    }

    if (dark) {
      blob(const Color(0x335B8DEF), 0.18, 0.12, 0.72);
      blob(const Color(0x2A9B7BFF), 0.92, 0.30, 0.62);
      blob(const Color(0x265B8DEF), 0.62, 0.92, 0.85);
    } else {
      blob(const Color(0x668CBCFF), 0.12, 0.10, 0.85);
      blob(const Color(0x55C9B6FF), 0.95, 0.32, 0.72);
      blob(const Color(0x66FFC9A8), 0.55, 0.96, 0.95);
    }
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter old) => old.dark != dark;
}

/// 毛玻璃容器：模糊背景 + 上下双色渐变 + 1px 白边 + 阴影。
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.blur = false,
    this.elevated = true,
    this.tint,
    this.padding,
    this.width,
    this.height,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final bool blur;
  final bool elevated;
  final Color? tint;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final dark = c.isDark;
    // 浅色玻璃往上提白：参考飞牛相册那种奶白磨砂，而不是灰玻璃
    final top = dark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.white.withValues(alpha: 0.86);
    final bottom = dark
        ? Colors.white.withValues(alpha: 0.05)
        : Colors.white.withValues(alpha: 0.68);
    final border = dark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.90);

    Widget content = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, bottom],
        ),
        border: Border.all(color: border, width: 1),
      ),
      child: tint == null
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: borderRadius,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    tint!.withValues(alpha: dark ? 0.22 : 0.18),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
    );

    Widget body = Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(child: content),
        Padding(
          padding: padding ?? EdgeInsets.zero,
          child: child,
        ),
      ],
    );

    body = ClipRRect(
      borderRadius: borderRadius,
      child: blur
          ? BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: body,
            )
          : body,
    );

    if (width != null || height != null) {
      body = SizedBox(width: width, height: height, child: body);
    }

    if (!elevated) return body;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.30 : 0.03),
            blurRadius: dark ? 16 : 14,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.38 : 0.06),
            blurRadius: dark ? 24 : 22,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: body,
    );
  }
}

/// 无涟漪按压：只做轻微缩放，不出现方形水波。
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.enabled = true,
    this.scaleDown = 0.96,
    this.behavior = HitTestBehavior.opaque,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool enabled;
  final double scaleDown;
  final HitTestBehavior behavior;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _pressed = false;

  void _set(bool value) {
    if (!widget.enabled) return;
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: widget.behavior,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.enabled ? widget.onTap : null,
      onLongPress: widget.enabled ? widget.onLongPress : null,
      child: AnimatedScale(
        scale: _pressed ? widget.scaleDown : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.tint,
    this.blur = false,
    this.onTap,
    this.contentPadding = const EdgeInsets.all(16),
  });

  final Widget child;
  final BorderRadius borderRadius;
  final Color? tint;
  final bool blur;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry contentPadding;

  @override
  Widget build(BuildContext context) {
    final card = Glass(
      borderRadius: borderRadius,
      tint: tint,
      blur: blur,
      child: Padding(padding: contentPadding, child: child),
    );
    if (onTap == null) return card;
    return Pressable(onTap: onTap, child: card);
  }
}

class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.child,
    this.onTap,
    this.size = 40,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scaleDown: 0.92,
      onTap: onTap,
      child: Glass(
        borderRadius: BorderRadius.circular(size / 2),
        elevated: false,
        width: size,
        height: size,
        child: Center(child: child),
      ),
    );
  }
}
