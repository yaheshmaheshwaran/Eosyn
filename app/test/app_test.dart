import 'dart:convert';

import 'package:eosyn/app_state.dart';
import 'package:eosyn/main.dart';
import 'package:eosyn/models.dart';
import 'package:eosyn/news_repository.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

final now = DateTime.now().toUtc();

Map<String, dynamic> item(String id, String title, List<String> cats, {String trust = 'press', int hoursAgo = 1}) => {
      'id': id,
      'title': title,
      'url': 'https://example.com/$id',
      'source': 'Example',
      'trust': trust,
      'published': now.subtract(Duration(hours: hoursAgo)).toIso8601String(),
      'categories': cats,
      'leaders': <String>[],
      'summary': 'Summary of $title.',
      'summary_by': 'gemini',
      'image': null,
      'logo': null,
      'logo_name': 'Example',
      'company': null,
      'score': 5.0,
      'also_covered_by': [
        {'source': 'Other', 'url': 'https://other.com/$id'}
      ],
    };

final sampleFeed = {
  'version': 1,
  'generated_at': now.toIso8601String(),
  'categories': defaultCategories.map((c) => {'id': c.id, 'name': c.name}).toList(),
  'items': [
    item('a', 'OpenAI ships a new reasoning model', ['updates', 'models'], trust: 'primary'),
    item('b', 'AI startup raises \$50M', ['startups'], hoursAgo: 20),
    item('c', 'Lex Fridman interviews a researcher', ['podcasts']),
  ],
};

Future<AppState> makeState({int status = 200, Map<String, Object>? prefsValues}) async {
  SharedPreferences.setMockInitialValues(prefsValues ?? {});
  final prefs = await SharedPreferences.getInstance();
  final client = MockClient((_) async => http.Response(jsonEncode(sampleFeed), status));
  return AppState(prefs, NewsRepository(prefs, client: client));
}

void main() {
  test('parses news.json', () {
    final feed = NewsFeed.fromJson(sampleFeed);
    expect(feed.items, hasLength(3));
    expect(feed.items.first.isPrimary, isTrue);
    expect(feed.items.first.alsoCoveredBy.first.source, 'Other');
  });

  test('rejects unknown version', () {
    expect(() => NewsFeed.fromJson({...sampleFeed, 'version': 2}), throwsFormatException);
  });

  test('toggles filter items and are saved', () async {
    final state = await makeState();
    await state.init();
    await state.refresh();
    expect(state.visibleItems, hasLength(3));
    state.toggle('podcasts');
    state.toggle('startups');
    expect(state.visibleItems.map((i) => i.id), ['a']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('eosyn.enabled')!.toSet(), {'updates', 'leaders', 'models'});
    state.dispose();
  });

  test('offline: keeps cached feed and reports error', () async {
    final cached = await makeState();
    await cached.init();
    await cached.refresh();
    cached.dispose();
    final prefs = await SharedPreferences.getInstance();
    final failing = AppState(
        prefs, NewsRepository(prefs, client: MockClient((_) async => http.Response('nope', 404))));
    await failing.init();
    await failing.refresh();
    expect(failing.feed!.items, hasLength(3));
    expect(failing.error, contains('404'));
    failing.dispose();
  });

  test('selecting a category and searching', () async {
    final state = await makeState();
    await state.init();
    await state.refresh();
    state.toggle('podcasts'); // off in All news...
    state.select('podcasts'); // ...but still shown when picked directly
    expect(state.visibleItems.map((i) => i.id), ['c']);
    state.select(null);
    expect(state.visibleItems.map((i) => i.id), ['a', 'b']);
    state.setQuery('raises');
    expect(state.visibleItems.map((i) => i.id), ['b']);
    expect(state.allCount, 2);
    state.dispose();
  });

  test('summary numbers and the Today filter', () async {
    final state = await makeState();
    await state.init();
    await state.refresh();
    // sample: a (1h, updates+models), b (20h, startups), c (1h, podcasts)
    expect(state.countWithin(const Duration(hours: 24)), 3);
    expect(state.countWithin(const Duration(hours: 6)), 2);
    expect(state.countWithin(const Duration(days: 7), category: 'models'), 1);
    final bins = state.histogram(span: const Duration(hours: 24), bins: 12);
    expect(bins.reduce((a, b) => a + b), 3);
    expect(bins.last, 2); // the two stories from 1 hour ago land in the newest slice
    state.setTodayOnly(true);
    expect(state.visibleItems, hasLength(3));
    state.dispose();
  });

  testWidgets('main window: sidebar toggles and story list', (tester) async {
    tester.view.physicalSize = const Size(1120, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = await makeState();
    await tester.pumpWidget(EosynApp(state: state));
    await tester.runAsync(() async {
      await state.init();
      await state.refresh();
    });
    await tester.pumpAndSettle();
    expect(find.text('OpenAI ships a new reasoning model'), findsOneWidget);
    expect(find.text('All news'), findsWidgets);
    expect(find.text('Official'), findsOneWidget);
    // Switch Podcasts off from the sidebar: the podcast story leaves All news.
    await tester.tap(find.byType(CupertinoSwitch).last);
    await tester.pumpAndSettle();
    expect(find.text('Lex Fridman interviews a researcher'), findsNothing);
    // Click the Startups row: only startup stories.
    await tester.tap(find.text('Startups & Business'));
    await tester.pumpAndSettle();
    expect(find.text('AI startup raises \$50M'), findsOneWidget);
    expect(find.text('OpenAI ships a new reasoning model'), findsNothing);
    state.dispose();
  });
}
