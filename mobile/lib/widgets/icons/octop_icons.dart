import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// 底部 tab 与二级页共用的图形枚举，对应原 Kotlin 的 Glyph。
enum TabGlyph {
  chat,
  person,
  star,
  clock,
  menu,
  tickets,
  folder,
  memory,
  calendar,
  digest,
  note,
  browser,
  health,
  settings,
}

/// Lucide 官方图标（ISC）。名称与 assets/icons/lucide 下的文件名一一对应。
class OctopIcon extends StatelessWidget {
  const OctopIcon(
    this.name, {
    super.key,
    this.size = 22,
    this.color,
  });

  final String name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/icons/lucide/$name.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(
        color ?? Theme.of(context).iconTheme.color ?? Colors.black,
        BlendMode.srcIn,
      ),
    );
  }
}

/// 与原实现一致：6 个走 Lucide，7 个手绘 Canvas（线宽 11.25%）。
class TabIcon extends StatelessWidget {
  const TabIcon(
    this.glyph, {
    super.key,
    required this.color,
    this.size = 21,
  });

  final TabGlyph glyph;
  final Color color;
  final double size;

  static const _lucide = {
    TabGlyph.chat: 'message-circle',
    TabGlyph.person: 'user',
    TabGlyph.star: 'sparkles',
    TabGlyph.menu: 'user',
    TabGlyph.tickets: 'list-todo',
    TabGlyph.folder: 'library',
    TabGlyph.memory: 'brain',
  };

  @override
  Widget build(BuildContext context) {
    final name = _lucide[glyph];
    if (name != null) {
      return OctopIcon(name, size: size, color: color);
    }
    return CustomPaint(
      size: Size.square(size),
      painter: _TabGlyphPainter(glyph, color),
    );
  }
}

class _TabGlyphPainter extends CustomPainter {
  _TabGlyphPainter(this.glyph, this.color);

  final TabGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.1125
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    Offset o(double x, double y) => Offset(s * x, s * y);

    switch (glyph) {
      case TabGlyph.health:
        final path = Path()
          ..moveTo(s * 0.08, s * 0.52)
          ..lineTo(s * 0.30, s * 0.52)
          ..lineTo(s * 0.40, s * 0.26)
          ..lineTo(s * 0.50, s * 0.78)
          ..lineTo(s * 0.60, s * 0.42)
          ..lineTo(s * 0.68, s * 0.52)
          ..lineTo(s * 0.92, s * 0.52);
        canvas.drawPath(path, p);
      case TabGlyph.clock:
        canvas.drawCircle(Offset(s / 2, s / 2), s * 0.36, p);
        canvas.drawLine(o(0.50, 0.30), o(0.50, 0.52), p);
        canvas.drawLine(o(0.50, 0.52), o(0.66, 0.60), p);
      case TabGlyph.calendar:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(s * 0.14, s * 0.20, s * 0.72, s * 0.68),
            Radius.circular(s * 0.16),
          ),
          p,
        );
        for (final x in [0.33, 0.67]) {
          canvas.drawLine(o(x, 0.10), o(x, 0.28), p);
        }
        canvas.drawLine(o(0.14, 0.42), o(0.86, 0.42), p);
      case TabGlyph.digest:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(s * 0.14, s * 0.15, s * 0.72, s * 0.70),
            Radius.circular(s * 0.12),
          ),
          p,
        );
        canvas.drawLine(o(0.28, 0.34), o(0.52, 0.34), p);
        canvas.drawLine(o(0.28, 0.50), o(0.72, 0.50), p);
        canvas.drawLine(o(0.28, 0.64), o(0.72, 0.64), p);
      case TabGlyph.note:
        final body = Path()
          ..moveTo(s * 0.16, s * 0.20)
          ..lineTo(s * 0.62, s * 0.20)
          ..lineTo(s * 0.84, s * 0.42)
          ..lineTo(s * 0.84, s * 0.82)
          ..lineTo(s * 0.16, s * 0.82)
          ..close();
        canvas.drawPath(body, p);
        canvas.drawLine(o(0.62, 0.20), o(0.62, 0.42), p);
        canvas.drawLine(o(0.62, 0.42), o(0.84, 0.42), p);
        for (final y in [0.58, 0.70]) {
          canvas.drawLine(o(0.30, y), o(0.68, y), p);
        }
      case TabGlyph.browser:
        canvas.drawCircle(Offset(s / 2, s / 2), s * 0.34, p);
        canvas.drawOval(
          Rect.fromLTWH(s * 0.16, s * 0.38, s * 0.68, s * 0.24),
          p,
        );
        canvas.drawLine(o(0.50, 0.16), o(0.50, 0.84), p);
      case TabGlyph.settings:
        final c = Offset(s / 2, s / 2);
        canvas.drawCircle(c, s * 0.26, p);
        canvas.drawCircle(c, s * 0.085, p);
        for (var i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          canvas.drawLine(
            Offset(c.dx + math.cos(a) * s * 0.26, c.dy + math.sin(a) * s * 0.26),
            Offset(c.dx + math.cos(a) * s * 0.40, c.dy + math.sin(a) * s * 0.40),
            p,
          );
        }
      default:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _TabGlyphPainter old) =>
      old.glyph != glyph || old.color != color;
}
