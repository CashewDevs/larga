import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lugar_lang/core/theme.dart';
import 'package:lugar_lang/models/release.dart';
import 'package:lugar_lang/services/data_cache.dart';
import 'package:lugar_lang/services/fare_repository.dart';
import 'package:lugar_lang/services/route_repository.dart';
import 'package:lugar_lang/services/update_service.dart';
import 'package:lugar_lang/viewmodels/fares_view_model.dart';
import 'package:lugar_lang/viewmodels/routes_view_model.dart';
import 'package:lugar_lang/viewmodels/update_view_model.dart';
import 'package:lugar_lang/views/settings/update_dialog.dart';
import 'package:lugar_lang/views/widgets/release_notes.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FileBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(File(key).readAsBytesSync());
}

const _notes = '''The first update.

### What's new
- **Faster** trip planning
- New routes: *42E*, [NAGA-IT](https://example.org)

### Install
1. Tap **Download**
2. Open `lugar-lang.apk`
''';

Map<String, dynamic> _release(String tag) => {
      'tag_name': tag,
      'name': 'Lugar Lang $tag',
      'html_url': 'https://github.com/CashewDevs/lugar-lang/releases/tag/$tag',
      'body': _notes,
      'assets': [
        {'name': 'lugar-lang-${tag.substring(1)}.apk', 'browser_download_url': 'https://dl.test/versioned.apk'},
        {'name': 'lugar-lang.apk', 'browser_download_url': 'https://dl.test/lugar-lang.apk'},
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('release notes: headings, lists, bold, links as text', () {
    final lines = ReleaseNotes.parse(_notes);
    expect(lines.map((l) => l.$1), ['p', 'h', 'li', 'li', 'h', 'ol:1', 'ol:2']);
    final spans = ReleaseNotes.inline('New routes: *42E*, [NAGA-IT](https://example.org) and **more**', const TextStyle());
    final plain = spans.map((s) => (s as TextSpan).text).join();
    expect(plain, 'New routes: 42E, NAGA-IT and more');
    expect((spans.last as TextSpan).style?.fontWeight, FontWeight.w700);
  });

  test('the stable lugar-lang.apk is preferred for Download', () {
    expect(ReleaseInfo.fromJson(_release('v1.1.0')).apkUrl, 'https://dl.test/lugar-lang.apk');
    expect(ReleaseInfo.fromJson(_release('v1.1.0')).notes, startsWith('The first update.'));
  });

  group('daily check', () {
    late DataCache cache;
    late RoutesViewModel routes;
    late FaresViewModel fares;
    var requests = 0;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      cache = DataCache(await SharedPreferences.getInstance());
      routes = RoutesViewModel(RouteRepository(bundle: _FileBundle(), cache: cache));
      await routes.load();
      final fareRepo = FareRepository(bundle: _FileBundle(), cache: cache);
      fares = FaresViewModel(fareRepo, await fareRepo.load());
      requests = 0;
    });

    UpdateViewModel vm(String tag, {bool offline = false}) => UpdateViewModel(
          service: UpdateService(client: MockClient((request) async {
            requests++;
            if (offline) throw const SocketException('offline');
            return http.Response(jsonEncode(_release(tag)), 200);
          })),
          routes: routes,
          fares: fares,
          currentAppVersion: '1.0.0',
          cache: cache,
        );

    test('a newer app pops up once a day; the same day nothing is checked', () async {
      final day1 = DateTime(2026, 12, 1, 8);
      expect(await vm('v1.1.0').checkIfDue(now: day1), isTrue);
      expect(requests, 1);
      expect(await vm('v1.1.0').checkIfDue(now: day1.add(const Duration(hours: 5))), isFalse);
      expect(requests, 1, reason: 'no request within a day');
      expect(await vm('v1.1.0').checkIfDue(now: day1.add(const Duration(hours: 25))), isTrue);
      expect(requests, 2);
    });

    test('up to date: no popup; offline: tried again next start', () async {
      final day = DateTime(2026, 12, 1, 8);
      expect(await vm('v1.0.0').checkIfDue(now: day), isFalse);
      SharedPreferences.setMockInitialValues({});
      cache = DataCache(await SharedPreferences.getInstance());
      expect(await vm('v1.1.0', offline: true).checkIfDue(now: day), isFalse);
      expect(await vm('v1.1.0').checkIfDue(now: day.add(const Duration(minutes: 1))), isTrue);
    });
  });

  testWidgets('update popup shows the notes, scrolls, and has Download and Later', (tester) async {
    final release = ReleaseInfo.fromJson({..._release('v1.1.0'), 'body': '$_notes\n${List.filled(40, '- more').join('\n')}'});
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(onPressed: () => showUpdateDialog(context, release), child: const Text('open')),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Lugar Lang 1.1.0 is here'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    expect(find.text("What's new"), findsOneWidget);
    // Long notes scroll inside the popup.
    await tester.drag(find.text("What's new"), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('Download'), findsOneWidget, reason: 'buttons stay visible while the notes scroll');
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.text('Lugar Lang 1.1.0 is here'), findsNothing);
  });
}
