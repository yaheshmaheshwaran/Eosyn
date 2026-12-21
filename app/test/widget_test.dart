import 'dart:convert';

import 'package:eosyn/app_state.dart';
import 'package:eosyn/main.dart';
import 'package:eosyn/models.dart';
import 'package:eosyn/news_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

final now = DateTime.now().toUtc();

Map<String, dynamic> item(String id, String title, List<String> cats, {double score = 5, String by = 'gemini'}) => {
      'id': id,
      'title': title,
      'url': 'https://example.com/$id',
      'source': 'TechCrunch',
      'trust': 'press',
      'published': now.subtract(const Duration(hours: 2)).toIso8601String(),
      'categories': cats,
      'leaders': <String>[],
      'summary': 'Summary of $title.',
      'summary_by': by,
      'image': null,
      'score': score,
      'also_covered_by': [
        {'source': 'The Verge', 'url': 'https://verge.com/x'}
      ],
    };

final sample = {
  'version': 1,
  'generated_at': now.subtract(const Duration(minutes: 30)).toIso8601String(),
  'categories': [
    {'id': 'updates', 'name': 'AI Updates'},
    {'id': 'leaders', 'name': 'Industry Leaders'},
    {'id': 'models', 'name': 'New Models'},
    {'id': 'startups', 'name': 'Startups & Business'},
    {'id': 'podcasts', 'name': 'Podcasts'},
  ],
  'items': [
    item('a', 'Moonshot releases Kimi K3', ['updates', 'models'], score: 6),
    item('b', 'AI startup raises \$50M', ['startups'], score: 4),
    item('c', 'Lex Fridman podcast on agents', ['podcasts'], score: 3, by: 'excerpt'),
  ],
};

class FakeWindow implements WindowController {
  bool widget = false;
  bool onTop = false;
  @override
  Future<void> setWidgetMode(bool on, {required bool alwaysOnTop}) async {
    widget = on;
    onTop = alwaysOnTop;
  }

  @override
  Future<void> setAlwaysOnTop(bool on) async => onTop = on;
}

Future<(AppState, FakeWindow)> makeState({int status = 200, Map<String, Object> prefs = const {}}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  final client = MockClient((_) async => http.Response(jsonEncode(sample), status));
  final window = FakeWindow();
  return (AppState(p, NewsRepository(p, client: client), window), window);
}

void main() {
  test('parses news.json and sorts visible items by score', () {
    final feed = NewsFeed.fromJson(sample);
    expect(feed.items, hasLength(3));
    expect(feed.visible({'startups', 'updates'}).map((i) => i.id), ['a', 'b']);
    expect(feed.items.first.alsoCoveredBy.single.source, 'The Verge');
    expect(feed.items.last.isAiSummary, isFalse);
  });

  test('rejects a newer, unknown feed version', () {
    expect(() => NewsFeed.fromJson({...sample, 'version': 99}), throwsFormatException);
  });

  test('timeAgo', () {
    final t = DateTime.utc(2026, 1, 1, 12);
    expect(timeAgo(t, now: t.add(const Duration(minutes: 5))), '5m ago');
    expect(timeAgo(t, now: t.add(const Duration(hours: 3))), '3h ago');
    expect(timeAgo(t, now: t.add(const Duration(days: 4))), '4d ago');
  });

  test('toggles persist and at least one stays on', () async {
    final (s, _) = await makeState();
    for (final id in ['updates', 'leaders', 'models', 'startups']) {
      s.toggle(id);
    }
    expect(s.enabled, {'podcasts'});
    s.toggle('podcasts'); // last one cannot be turned off
    expect(s.enabled, {'podcasts'});
    final p = await SharedPreferences.getInstance();
    expect(p.getStringList('toggles'), ['podcasts']);
  });

  test('falls back to the cached feed when offline', () async {
    final (s, _) = await makeState(prefs: {'feed.cache': jsonEncode(sample)}, status: 500);
    expect(s.feed, isNotNull); // loaded from cache at startup
    await s.refresh();
    expect(s.showingCache, isTrue);
    expect(s.error, contains('500'));
    expect(s.feed!.items, hasLength(3));
  });

  test('404 explains that the workflow has not run yet', () async {
    final (s, _) = await makeState(status: 404);
    await s.refresh();
    expect(s.feed, isNull);
    expect(s.error, contains('workflow'));
  });

  testWidgets('shows news, toggles categories, switches to widget mode', (tester) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final (s, window) = await makeState();
    await tester.pumpWidget(EosynApp(state: s, desktop: false));
    await tester.runAsync(s.start);
    await tester.pumpAndSettle();

    expect(find.text('Moonshot releases Kimi K3'), findsOneWidget);
    expect(find.text('AI startup raises \$50M'), findsOneWidget);
    expect(find.textContaining('Updated 30m ago'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('chip-startups')));
    await tester.pumpAndSettle();
    expect(find.text('AI startup raises \$50M'), findsNothing);

    await tester.tap(find.byTooltip('Widget mode'));
    await tester.pumpAndSettle();
    expect(window.widget, isTrue);
    expect(find.byTooltip('Open full app'), findsOneWidget);
    expect(find.text('Moonshot releases Kimi K3'), findsOneWidget);

    await tester.tap(find.byTooltip('Keep on top'));
    await tester.pumpAndSettle();
    expect(window.onTop, isTrue);
  });
}
