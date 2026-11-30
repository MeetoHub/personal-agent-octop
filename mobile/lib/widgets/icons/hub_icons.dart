import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// 「我的」功能中心的 14 个线性图标，画法与 Kotlin 原实现一致：
/// 24 视口、线宽 = 边长 11.25%、圆头圆角。
enum HubGlyph {
  library,
  skill,
  connector,
  channel,
  cloud,
  usage,
  model,
  user,
  app,
  security,
  plugin,
  storage,
  device,
  clock,
}

class HubIcon extends StatelessWidget {
  const HubIcon(
    this.glyph, {
    super.key,
    required this.color,
    this.size = 19,
  });

  final HubGlyph glyph;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _HubIconPainter(glyph, color),
    );
  }
}

class _HubIconPainter extends CustomPainter {
  _HubIconPainter(this.glyph, this.color);

  final HubGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final stroke = s * 0.1125;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    Offset o(double x, double y) => Offset(s * x, s * y);

    void line(double x1, double y1, double x2, double y2) =>
        canvas.drawLine(o(x1, y1), o(x2, y2), p);

    void circle(double cx, double cy, double r, [Paint? paint]) =>
        canvas.drawCircle(o(cx, cy), s * r, paint ?? p);

    void rrect(double x, double y, double w, double h, double r,
        [Paint? paint]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(s * x, s * y, s * w, s * h),
          Radius.circular(s * r),
        ),
        paint ?? p,
      );
    }

    void oval(double x, double y, double w, double h) {
      canvas.drawOval(Rect.fromLTWH(s * x, s * y, s * w, s * h), p);
    }

    switch (glyph) {
      case HubGlyph.library:
        rrect(0.14, 0.18, 0.60, 0.64, 0.08);
        line(0.74, 0.20, 0.86, 0.82);
        line(0.28, 0.38, 0.62, 0.38);
        line(0.28, 0.58, 0.62, 0.58);
      case HubGlyph.skill:
        _star(canvas, s, p);
      case HubGlyph.connector:
        circle(0.33, 0.50, 0.165);
        circle(0.67, 0.50, 0.165);
      case HubGlyph.channel:
        rrect(0.12, 0.16, 0.76, 0.56, 0.22);
        final tail = Path()
          ..moveTo(s * 0.32, s * 0.70)
          ..lineTo(s * 0.30, s * 0.88)
          ..lineTo(s * 0.48, s * 0.70);
        canvas.drawPath(tail, p);
      case HubGlyph.cloud:
        final path = Path()
          ..moveTo(s * 0.26, s * 0.72)
          ..cubicTo(s * 0.08, s * 0.72, s * 0.08, s * 0.46, s * 0.28, s * 0.46)
          ..cubicTo(s * 0.28, s * 0.24, s * 0.62, s * 0.20, s * 0.66, s * 0.44)
          ..cubicTo(s * 0.90, s * 0.42, s * 0.94, s * 0.72, s * 0.72, s * 0.72)
          ..lineTo(s * 0.26, s * 0.72);
        canvas.drawPath(path, p);
      case HubGlyph.usage:
        rrect(0.145, 0.52, 0.12, 0.30, 0.04);
        rrect(0.440, 0.30, 0.12, 0.52, 0.04);
        rrect(0.735, 0.42, 0.12, 0.40, 0.04);
      case HubGlyph.model:
        rrect(0.24, 0.24, 0.52, 0.52, 0.10);
        circle(0.50, 0.50, 0.09);
        line(0.50, 0.08, 0.50, 0.24);
        line(0.50, 0.76, 0.50, 0.92);
        line(0.08, 0.50, 0.24, 0.50);
        line(0.76, 0.50, 0.92, 0.50);
      case HubGlyph.user:
        circle(0.50, 0.34, 0.16);
        final path = Path()
          ..moveTo(s * 0.20, s * 0.84)
          ..cubicTo(s * 0.22, s * 0.60, s * 0.78, s * 0.60, s * 0.80, s * 0.84);
        canvas.drawPath(path, p);
      case HubGlyph.app:
        line(0.12, 0.32, 0.88, 0.32);
        line(0.12, 0.68, 0.88, 0.68);
        circle(
          0.36,
          0.32,
          0.11,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke * 1.1
            ..strokeCap = StrokeCap.round,
        );
        circle(
          0.64,
          0.68,
          0.11,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke * 1.1
            ..strokeCap = StrokeCap.round,
        );
      case HubGlyph.security:
        final path = Path()
          ..moveTo(s * 0.50, s * 0.12)
          ..lineTo(s * 0.82, s * 0.26)
          ..lineTo(s * 0.82, s * 0.54)
          ..cubicTo(s * 0.82, s * 0.76, s * 0.64, s * 0.86, s * 0.50, s * 0.90)
          ..cubicTo(s * 0.36, s * 0.86, s * 0.18, s * 0.76, s * 0.18, s * 0.54)
          ..lineTo(s * 0.18, s * 0.26)
          ..close();
        canvas.drawPath(path, p);
      case HubGlyph.plugin:
        final path = Path()
          ..moveTo(s * 0.14, s * 0.20)
          ..lineTo(s * 0.44, s * 0.20)
          ..lineTo(s * 0.44, s * 0.30)
          ..cubicTo(s * 0.56, s * 0.24, s * 0.56, s * 0.46, s * 0.44, s * 0.40)
          ..lineTo(s * 0.44, s * 0.52)
          ..lineTo(s * 0.86, s * 0.52)
          ..lineTo(s * 0.86, s * 0.86)
          ..lineTo(s * 0.14, s * 0.86)
          ..close();
        canvas.drawPath(path, p);
      case HubGlyph.storage:
        oval(0.18, 0.14, 0.64, 0.24);
        line(0.18, 0.26, 0.18, 0.74);
        line(0.82, 0.26, 0.82, 0.74);
        final arc = Path()
          ..moveTo(s * 0.18, s * 0.44)
          ..cubicTo(s * 0.18, s * 0.60, s * 0.82, s * 0.60, s * 0.82, s * 0.44);
        canvas.drawPath(arc, p);
        oval(0.18, 0.62, 0.64, 0.24);
      case HubGlyph.device:
        rrect(0.28, 0.10, 0.44, 0.80, 0.12);
        line(0.42, 0.78, 0.58, 0.78);
      case HubGlyph.clock:
        circle(0.50, 0.50, 0.36);
        line(0.50, 0.30, 0.50, 0.52);
        line(0.50, 0.52, 0.66, 0.60);
    }
  }

  void _star(Canvas canvas, double s, Paint p) {
    final cx = s / 2;
    final cy = s / 2;
    final outer = s * 0.38;
    final inner = s * 0.13;
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final angle = (i * 45 - 90) * math.pi / 180;
      final r = i.isEven ? outer : inner;
      final x = cx + r * math.cos(angle);
      final y = cy + r * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _HubIconPainter old) =>
      old.glyph != glyph || old.color != color;
}
