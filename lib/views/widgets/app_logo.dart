import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Lugar Lang's mark: a route line shaped like an "L" that starts at a ring (where you board)
/// and ends at a dot (where you para). Same geometry as assets/brand/logo.svg and the
/// launcher icons (rendered by tool/render_logo_test.dart).
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 48, this.background, this.foreground});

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
          painter: AppLogoPainter(background: background ?? brandBlue, foreground: foreground ?? Colors.white),
        ),
      );
}

/// Just the mark (no tile), sized and coloured like an icon: it follows the surrounding
/// [IconTheme], e.g. inside a button.
class AppMark extends StatelessWidget {
  const AppMark({super.key, this.size});

  final double? size;

  @override
  Widget build(BuildContext context) {
    final icon = IconTheme.of(context);
    final side = size ?? icon.size ?? 24;
    return CustomPaint(
      size: Size.square(side),
      // Scaled up so the mark, not its tile padding, fills the icon box.
      painter: AppLogoPainter(foreground: icon.color ?? Colors.white, scale: 1.65),
    );
  }
}

class AppLogoPainter extends CustomPainter {
  const AppLogoPainter({this.background, this.foreground = Colors.white, this.scale = 1});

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
  bool shouldRepaint(AppLogoPainter old) =>
      old.background != background || old.foreground != foreground || old.scale != scale;
}

/// The logo mark drawn in stages, for the intro: the start ring pops in, a dot travels down
/// the route and draws it, and the destination dot pops in when it arrives. Each value runs
/// 0 → 1 (scales may overshoot slightly for a springy pop).
class AppMarkIntroPainter extends CustomPainter {
  const AppMarkIntroPainter({
    required this.ring,
    required this.line,
    required this.dot,
    this.color = Colors.white,
    this.scale = 1,
  });

  final double ring;
  final double line;
  final double dot;
  final Color color;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale)
      ..translate(-s / 2, -s / 2);

    final ringCenter = Offset(AppLogoPainter._x * s, AppLogoPainter._ringY * s);
    final dotCenter = Offset(AppLogoPainter._dotX * s, AppLogoPainter._cornerY * s);
    final fill = Paint()..color = color;

    // The route, drawn up to [line].
    if (line > 0) {
      final route = Path()
        ..moveTo(AppLogoPainter._x * s, (AppLogoPainter._ringY + AppLogoPainter._ringR) * s)
        ..lineTo(AppLogoPainter._x * s, (AppLogoPainter._cornerY - AppLogoPainter._cornerR) * s)
        ..arcTo(
          Rect.fromCircle(
            center: Offset((AppLogoPainter._x + AppLogoPainter._cornerR) * s,
                (AppLogoPainter._cornerY - AppLogoPainter._cornerR) * s),
            radius: AppLogoPainter._cornerR * s,
          ),
          math.pi,
          -math.pi / 2,
          false,
        )
        ..lineTo(dotCenter.dx, dotCenter.dy);
      final metric = route.computeMetrics().first;
      final drawn = metric.length * line.clamp(0.0, 1.0);
      canvas.drawPath(
        metric.extractPath(0, drawn),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = AppLogoPainter._stroke * s
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      // The traveller: a dot riding the tip of the line until it reaches the destination.
      if (line < 1) {
        final tip = metric.getTangentForOffset(drawn)!.position;
        canvas.drawCircle(tip, AppLogoPainter._stroke * 0.75 * s, fill);
      }
    }

    if (ring > 0) {
      canvas.drawCircle(
        ringCenter,
        AppLogoPainter._ringR * s * ring,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = AppLogoPainter._ringStroke * s * ring.clamp(0.0, 1.0),
      );
    }
    if (dot > 0) canvas.drawCircle(dotCenter, AppLogoPainter._dotR * s * dot, fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(AppMarkIntroPainter old) =>
      old.ring != ring || old.line != line || old.dot != dot || old.color != color || old.scale != scale;
}
