// Photographs the real app on the film's clock.
// flutter test --dart-define=OUT=<folder> --dart-define=FONTS=<folder> --dart-define=PICS=<folder> --dart-define=FROM=.. --dart-define=TO=.. --dart-define=PX=4
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:eosyn/ai/ai_summaries.dart';
import 'package:eosyn/ai/key_store.dart';
import 'package:eosyn/app_state.dart';
import 'package:eosyn/main.dart';
import 'package:eosyn/models.dart';
import 'package:eosyn/news_repository.dart';
import 'package:eosyn/ui/parts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const out = String.fromEnvironment('OUT'), fonts = String.fromEnvironment('FONTS'), pics = String.fromEnvironment('PICS');
const from = int.fromEnvironment('FROM', defaultValue: 440), to = int.fromEnvironment('TO', defaultValue: 870);
const px = int.fromEnvironment('PX', defaultValue: 4);

class NoKeys implements KeyStore {
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String key) async {}
  @override
  Future<void> delete() async {}
}

void main() {
  testWidgets('film', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    HttpOverrides.global = null;
    tester.view.physicalSize = Size(1120.0 * px, 760.0 * px);
    tester.view.devicePixelRatio = px.toDouble();
    final timing = jsonDecode(File('../timing.json').readAsStringSync()) as Map<String, dynamic>;
    final cues = timing['cues'] as Map<String, dynamic>;
    final raw = (jsonDecode(File('stories.json').readAsStringSync()) as List).cast<List>();
    final index = <String, String>{}, pointer = <String, List<double>>{}, rects = <String, List<double>>{};
    final now = DateTime.now().toUtc();
    late HttpServer server;

    await tester.runAsync(() async {
      // The Mac's own font, as the app uses it.
      for (final family in ['.AppleSystemUIFont', '.SF Pro Text', '.SF Pro Display', 'CupertinoSystemText', 'CupertinoSystemDisplay', 'Roboto']) {
        final loader = FontLoader(family);
        for (final f in Directory(fonts).listSync().whereType<File>().where((f) => f.path.endsWith('.ttf'))) {
          loader.addFont(f.readAsBytes().then((b) => ByteData.sublistView(b)));
        }
        await loader.load();
      }
      final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
      for (final f in manifest.cast<Map<String, dynamic>>()) {
        final loader = FontLoader(f['family'] as String);
        for (final a in (f['fonts'] as List).cast<Map<String, dynamic>>()) {
          loader.addFont(rootBundle.load(a['asset'] as String));
        }
        await loader.load();
      }
      server = await HttpServer.bind('127.0.0.1', 0);
      server.listen((q) async {
        q.response.headers.contentType = ContentType('image', 'png');
        q.response.add(await File('$pics/${q.uri.pathSegments.last}').readAsBytes());
        await q.response.close();
      });
    });

    Map<String, dynamic> item(List s, double hours) => {
          'id': '${s[3]}', 'title': s[3], 'url': 'https://example.com', 'source': s[0], 'trust': 'press',
          'published': now.subtract(Duration(minutes: (hours * 60).round())).toIso8601String(),
          'categories': [s[1]], 'leaders': <String>[], 'summary': s[4], 'details': s[5], 'summary_by': 'excerpt', 'score': 5.0,
          'image': s[6] == '' ? null : 'http://127.0.0.1:${server.port}/${s[6]}.png', 'logo': null, 'logo_name': s[0], 'company': null, 'also_covered_by': <dynamic>[],
        };
    String feed(List<Map<String, dynamic>> items) => jsonEncode({
          'version': 1, 'generated_at': now.add(const Duration(minutes: 20)).toIso8601String(),
          'categories': defaultCategories.map((c) => {'id': c.id, 'name': c.name}).toList(), 'items': items,
        });
    final first = [for (final s in raw) item(s, (s[2] as num).toDouble() + .2)];
    final fresh = [
      item(['Lab Journal', 'updates', 0, 'A gentle robot hand learns to hold an egg', 'It feels the shell before it squeezes. The same touch now helps it pick fruit without a bruise.', 'More soon.', 'updates'], 0.05),
      item(['Model Notes', 'models', 0, 'A translator that works without a network', 'Forty languages, stored on the device.', 'The word lists are open.', ''], 0.05),
      item(['Open Lab', 'updates', 0, 'Free course teaches how models learn', 'Ten short lessons, and nothing to install.', 'The first lesson takes six minutes.', ''], 0.1),
      ...[for (final s in raw) item(s, (s[2] as num).toDouble() + 3.2)],
    ];
    String body = feed(first);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = AppState(prefs, NewsRepository(prefs, client: MockClient((_) async => http.Response.bytes(utf8.encode(body), 200))));
    final key = GlobalKey();
    state.loading = true;
    await tester.pumpWidget(RepaintBoundary(key: key, child: EosynApp(state: state, ai: AiSummaries(prefs, keys: NoKeys()))));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(700, 720));
    var at = const Offset(700, 720);
    final moves = <(int, int, Offset, Offset)>[];
    String? last;
    Future<void> shoot(String name) async {
      await tester.runAsync(() async {
        final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: px.toDouble());
        final raw = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        final bytes = raw.buffer.asUint8List();
        var h = 0xcbf29ce484222325;
        for (var i = 0; i < bytes.length; i += 4) { h = (h ^ (bytes[i] | bytes[i + 1] << 8 | bytes[i + 2] << 16)) * 0x100000001b3; }
        final id = h.toUnsigned(48).toRadixString(16);
        if (id != last && !File('$out/$id.png').existsSync()) {
          File('$out/$id.png').writeAsBytesSync((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        }
        last = id; index[name] = id; image.dispose();
      });
    }

    void note(String name, Finder f) { if (f.evaluate().isNotEmpty) { final r = tester.getRect(f.first); rects[name] = [r.left, r.top, r.width, r.height]; } }
    Offset switchAt(int n) => tester.getCenter(find.byType(MiniSwitch).at(n));
    final sw = (cues['switch'] as List).cast<int>(), more = cues['more'] as int, refresh = cues['refresh'] as int, freshIn = cues['fresh_in'] as int;
    void go(int a, int b, Offset p) => moves.add((a, b, at, p));

    // The app before its news: its own loading page.
    await tester.pump(const Duration(milliseconds: 600));
    for (var i = 0; i < 6; i++) { await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60))); await tester.pump(const Duration(milliseconds: 20)); }
    if (from <= 468) await shoot('loading');
    await tester.runAsync(() async { state.loading = false; await state.refresh(); });
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    }
    await tester.pump(const Duration(seconds: 1));
    for (final s in raw) { note('story:${s[3]}', find.text(s[3] as String)); }
    note('sidebar', find.text('Categories'));

    for (var f = cues['last_in'] as int; f <= to; f++) {
      // Which categories stay: updates, leaders and models.
      if (f == sw[0] - 26) go(f, sw[0] - 3, switchAt(4));
      if (f == sw[0] + 4) go(f, sw[1] - 3, switchAt(3));
      if (f == sw[1] + 4) go(f, sw[2] - 3, switchAt(1));
      if (f == more - 34) go(f, more - 4, tester.getCenter(find.text('Show more').first));
      for (final m in moves) {
        if (f < m.$1 || f > m.$2) continue;
        final t = Curves.easeInOutCubic.transform((f - m.$1) / (m.$2 - m.$1));
        at = Offset.lerp(m.$3, m.$4, t)! + Offset(0, -18 * 4 * t * (1 - t) * .5);
        if (f == m.$2) at = m.$4;
        await mouse.moveTo(at);
      }
      if (sw.contains(f - 1 + 1) || f == more) await mouse.down(at);
      if (sw.contains(f - 2) || f == more + 2) await mouse.up();
      if (f == refresh) {
        state.loading = true; state.notifyListeners(); // the app checks by itself; the download takes a moment, as on a real network
      }
      if (f == freshIn) {
        body = feed(fresh);
        await tester.runAsync(() async { state.loading = false; await state.refresh(); await Future<void>.delayed(const Duration(milliseconds: 80)); });
      }
      await tester.pump(const Duration(microseconds: 41667));
      if (f >= freshIn && f < freshIn + 6) await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      pointer['$f'] = [at.dx, at.dy, (sw.any((s) => f >= s && f < s + 3) || (f >= more && f < more + 3)) ? 1 : 0];
      if (f >= from) await shoot('$f');
      if (f == more + 30) note('open', find.text('Show less'));
    }
    File('$out/index_$from.json').writeAsStringSync(jsonEncode({'px': px, 'frames': index, 'pointer': pointer, 'rects': rects}));
    await tester.runAsync(() => server.close(force: true));
    await mouse.removePointer();
    state.dispose();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30)); // let the app's timers run out
    debugDefaultTargetPlatformOverride = null;
  }, timeout: const Timeout(Duration(minutes: 9)));
}
