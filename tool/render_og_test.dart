// Renders the website's link-preview image (docs/assets/og.png, 1200x630) with the app's
// logo and font:
//
//   flutter test tool/render_og_test.dart
//
// Lives in tool/, not test/, so it doesn't run with the normal test suite.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lugar_lang/views/widgets/app_logo.dart';

Future<void> _loadFont() async {
  final loader = FontLoader('PlusJakartaSans');
  for (final w in ['Regular', 'Bold', 'ExtraBold']) {
    loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/PlusJakartaSans-$w.ttf').readAsBytesSync())));
  }
  await loader.load();
}

void _text(Canvas canvas, String text, Offset at, double size, FontWeight weight, Color color, double maxWidth) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: size, fontWeight: weight, color: color, height: 1.15),
    ),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: maxWidth);
  painter.paint(canvas, at);
}

void main() {
  testWidgets('render og.png', (tester) async {
    await tester.runAsync(() async {
      await _loadFont();
      const w = 1200.0, h = 630.0;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = AppLogo.brandBlue);
      // The mark, big, on the right; text on the left.
      canvas.save();
      canvas.translate(760, 95);
      const AppLogoPainter(scale: 1.25).paint(canvas, const Size.square(440));
      canvas.restore();
      _text(canvas, 'Lugar Lang', const Offset(80, 150), 96, FontWeight.w800, Colors.white, 700);
      _text(canvas, 'Find the right jeepney in Metro Cebu', const Offset(84, 285), 38, FontWeight.w700,
          Colors.white, 640);
      _text(canvas, 'Which jeep to ride, where to wait, where to para, and the fare. Free, works offline.',
          const Offset(84, 400), 28, FontWeight.w400, const Color(0xE6FFFFFF), 620);
      final image = await recorder.endRecording().toImage(w.toInt(), h.toInt());
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('docs/assets/og.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
  });
}
