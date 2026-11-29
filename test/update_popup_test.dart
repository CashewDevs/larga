import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lugar_lang/core/theme.dart';
import 'package:lugar_lang/models/release.dart';
import 'package:lugar_lang/services/apk_installer.dart';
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

  late DataCache cache;
  late RoutesViewModel routes;
  late FaresViewModel fares;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    cache = DataCache(await SharedPreferences.getInstance());
    routes = RoutesViewModel(RouteRepository(bundle: _FileBundle(), cache: cache));
    await routes.load();
    final fareRepo = FareRepository(bundle: _FileBundle(), cache: cache);
    fares = FaresViewModel(fareRepo, await fareRepo.load());
  });

  test('release notes: headings, lists, bold, links as text', () {
    final lines = ReleaseNotes.parse(_notes);
    expect(lines.map((l) => l.$1), ['p', 'h', 'li', 'li', 'h', 'ol:1', 'ol:2']);
    final spans = ReleaseNotes.inline('New routes: *42E*, [NAGA-IT](https://example.org) and **more**', const TextStyle());
    final plain = spans.map((s) => (s as TextSpan).text).join();
    expect(plain, 'New routes: 42E, NAGA-IT and more');
    expect((spans.last as TextSpan).style?.fontWeight, FontWeight.w700);
  });

  test('the stable lugar-lang.apk is the one downloaded', () {
    final r = ReleaseInfo.fromJson(_release('v1.1.0'));
    expect(r.apkUrl, 'https://dl.test/lugar-lang.apk');
    expect(r.notes, startsWith('The first update.'));
  });

  group('daily check', () {
    var requests = 0;
    setUp(() => requests = 0);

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

  group('in-app download and install', () {
    late Directory dir;
    final apkBytes = List<int>.generate(300000, (i) => i % 251);
    final digest = sha256.convert(apkBytes).toString();

    setUp(() => dir = Directory.systemTemp.createTempSync('lugar_lang_update'));
    tearDown(() => dir.deleteSync(recursive: true));

    Map<String, dynamic> release({String? sha}) => {
          ..._release('v9.9.0'),
          'assets': [
            {
              'name': 'lugar-lang.apk',
              'browser_download_url': 'https://dl.test/lugar-lang.apk',
              'size': apkBytes.length,
              'digest': 'sha256:${sha ?? digest}',
            },
          ],
        };

    (UpdateViewModel, List<String>) build({List<int>? served, String? sha, String? installError}) {
      final opened = <String>[];
      final client = MockClient.streaming((request, _) async {
        if (request.url.host == 'api.github.com') {
          return http.StreamedResponse(Stream.value(utf8.encode(jsonEncode(release(sha: sha)))), 200);
        }
        final bytes = served ?? apkBytes;
        // Served in chunks, like a real download.
        return http.StreamedResponse(
          Stream.fromIterable([
            for (var i = 0; i < bytes.length; i += 50000) bytes.sublist(i, (i + 50000).clamp(0, bytes.length)),
          ]),
          200,
          contentLength: bytes.length,
        );
      });
      final vm = UpdateViewModel(
        service: UpdateService(client: client),
        routes: routes,
        fares: fares,
        currentAppVersion: '1.0.0',
        cache: cache,
        installer: ApkInstaller(
          client: client,
          directory: () async => dir,
          open: (path) async {
            opened.add(path);
            return installError;
          },
        ),
      );
      return (vm, opened);
    }

    test('downloads inside the app with progress, checks it, then opens the installer', () async {
      final (vm, opened) = build();
      await vm.check();
      final progress = <double>[];
      vm.addListener(() {
        if (vm.progress != null) progress.add(vm.progress!);
      });
      await vm.downloadUpdate();
      expect(vm.downloadState, DownloadState.ready);
      expect(progress.last, 1.0);
      expect(progress.length, greaterThan(3), reason: 'progress is reported along the way');
      expect(opened, [endsWith('lugar-lang-9.9.0.apk')]);
      expect(File(opened.single).lengthSync(), apkBytes.length);
      expect(vm.installError, isNull);
    });

    test('a damaged download is rejected, leaves nothing behind, and can be tried again', () async {
      final (vm, opened) = build(served: apkBytes.sublist(0, 1000));
      await vm.check();
      await vm.downloadUpdate();
      expect(vm.downloadState, DownloadState.failed);
      expect(vm.downloadError, contains('damaged'));
      expect(opened, isEmpty);
      expect(dir.listSync(), isEmpty);
    });

    test('a wrong checksum is rejected', () async {
      final (vm, opened) = build(sha: '0' * 64);
      await vm.check();
      await vm.downloadUpdate();
      expect(vm.downloadState, DownloadState.failed);
      expect(opened, isEmpty);
    });

    test('cancel stops the download; an installer problem is shown', () async {
      final (vm, _) = build();
      await vm.check();
      final download = vm.downloadUpdate();
      vm.cancelDownload();
      await download;
      expect(vm.downloadState, DownloadState.idle);

      final (vm2, _) = build(installError: 'Allow Lugar Lang to install apps');
      await vm2.check();
      await vm2.downloadUpdate();
      expect(vm2.downloadState, DownloadState.ready);
      expect(vm2.installError, contains('install apps'));
    });

    testWidgets('the popup: notes, Download, then Install, with no browser', (tester) async {
      final (vm, opened) = build();
      await tester.runAsync(vm.check);
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(onPressed: () => showUpdateDialog(context, vm), child: const Text('open')),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Lugar Lang 9.9.0 is here'), findsOneWidget);
      expect(find.text("What's new"), findsOneWidget);

      // Tapped in real time, so the (mock) download runs like it would on a phone.
      await tester.runAsync(() async {
        await tester.tap(find.text('Download'));
        while (vm.downloadState != DownloadState.ready && vm.downloadState != DownloadState.failed) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pumpAndSettle();
      expect(vm.downloadState, DownloadState.ready);
      expect(find.widgetWithText(FilledButton, 'Install'), findsOneWidget);
      expect(opened, hasLength(1), reason: 'the installer opens by itself once downloaded');
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(find.text('Lugar Lang 9.9.0 is here'), findsNothing);
    });
  });
}
