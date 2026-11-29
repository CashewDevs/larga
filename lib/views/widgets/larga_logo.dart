import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Larga's mark: a route line shaped like an "L" that starts at a ring (where you board)
/// and ends at a dot (where you para). Same geometry as assets/brand/logo.svg and the
/// launcher icons (rendered by tool/render_logo_test.dart).
class LargaLogo extends StatelessWidget {
  const LargaLogo({super.key, this.size = 48, this.background, this.foreground});

  final double size;

  /// Defaults to the brand blue tile with a white mark.
  final Color? background;
  final Color? foreground;

  static const brandBlue = Color(0xFF1E6BFF);

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.28),
        child: CustomPaint(
          size: Size.square(size),
          painter: LargaLogoPainter(background: background ?? brandBlue, foreground: foreground ?? Colors.white),
        ),
      );
}

/// Just the mark (no tile), sized and coloured like an icon: it follows the surrounding
/// [IconTheme], e.g. inside a button.
class LargaMark extends StatelessWidget {
  const LargaMark({super.key, this.size});

  final double? size;

  @override
  Widget build(BuildContext context) {
    final icon = IconTheme.of(context);
    final side = size ?? icon.size ?? 24;
    return CustomPaint(
      size: Size.square(side),
      // Scaled up so the mark, not its tile padding, fills the icon box.
      painter: LargaLogoPainter(foreground: icon.color ?? Colors.white, scale: 1.65),
    );
  }
}

class LargaLogoPainter extends CustomPainter {
  const LargaLogoPainter({this.background, this.foreground = Colors.white, this.scale = 1});

  /// Null paints only the mark (transparent background, e.g. an adaptive icon foreground).
  final Color? background;
  final Color foreground;

  /// Shrinks the mark around the centre (adaptive icons keep it inside their safe zone).
  final double scale;

  // Geometry in units of the icon's side.
  static const _x = 0.355; // the L's vertical stroke
  static const _ringY = 0.285; // ring centre
  static const _ringR = 0.06;
  static const _ringStroke = 0.05;
  static const _cornerY = 0.705; // the L's horizontal stroke
  static const _cornerR = 0.13;
  static const _dotX = 0.665;
  static const _dotR = 0.085;
  static const _stroke = 0.084;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    if (background != null) canvas.drawRect(Offset.zero & size, Paint()..color = background!);
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale)
      ..translate(-s / 2, -s / 2);

    final line = Paint()
      ..color = foreground
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke * s
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      // Starts inside the ring's stroke and ends at the dot's centre, so no line end shows.
      ..moveTo(_x * s, (_ringY + _ringR) * s)
      ..lineTo(_x * s, (_cornerY - _cornerR) * s)
      ..arcTo(
        Rect.fromCircle(center: Offset((_x + _cornerR) * s, (_cornerY - _cornerR) * s), radius: _cornerR * s),
        math.pi,
        -math.pi / 2,
        false,
      )
      ..lineTo(_dotX * s, _cornerY * s);
    canvas.drawPath(path, line);

    canvas.drawCircle(
      Offset(_x * s, _ringY * s),
      _ringR * s,
      Paint()
        ..color = foreground
        ..style = PaintingStyle.stroke
        ..strokeWidth = _ringStroke * s,
    );
    canvas.drawCircle(Offset(_dotX * s, _cornerY * s), _dotR * s, Paint()..color = foreground);
    canvas.restore();
  }

  @override
  bool shouldRepaint(LargaLogoPainter old) =>
      old.background != background || old.foreground != foreground || old.scale != scale;
}
