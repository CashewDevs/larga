// Renders the launcher icon PNGs from LargaLogoPainter (the single source of the logo):
//
//   flutter test tool/render_logo_test.dart
//   dart run flutter_launcher_icons
//
// Lives in tool/, not test/, so it doesn't run with the normal test suite.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:larga/views/widgets/larga_logo.dart';

Future<void> _render(String path, LargaLogoPainter painter, {int size = 1024}) async {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), Size.square(size.toDouble()));
  final image = await recorder.endRecording().toImage(size, size);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  testWidgets('render launcher icons', (tester) async {
    await tester.runAsync(() async {
      // Full square icon (iOS, Android before 8, Play Store).
      await _render('assets/brand/icon.png', const LargaLogoPainter(background: LargaLogo.brandBlue));
      // Android adaptive icon foreground: transparent, mark inside the 66% safe zone.
      await _render('assets/brand/icon_foreground.png', const LargaLogoPainter(scale: 0.72));
      // Android 13 themed (monochrome) icon.
      await _render('assets/brand/icon_monochrome.png', const LargaLogoPainter(scale: 0.72, foreground: Colors.black));
      // Status bar icon for notifications (Android uses only its alpha).
      await _render(
        'android/app/src/main/res/drawable-nodpi/ic_stat_larga.png',
        const LargaLogoPainter(scale: 1.2),
        size: 96,
      );
    });
  });
}
