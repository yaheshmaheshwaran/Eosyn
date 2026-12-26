import 'dart:convert';

import 'package:eosyn/ai/ai_summaries.dart';
import 'package:eosyn/ai/key_store.dart';
import 'package:eosyn/app_state.dart';
import 'package:eosyn/main.dart';
import 'package:eosyn/models.dart';
import 'package:eosyn/news_repository.dart';
import 'package:eosyn/ui/front_page.dart';
import 'package:eosyn/ui/parts.dart';
import 'package:eosyn/ui/sidebar.dart';
import 'package:eosyn/ui/story_row.dart';
import 'package:eosyn/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

class MemoryKeys implements KeyStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String key) async => value = key;
  @override
  Future<void> delete() async => value = null;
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
    await tester.pumpWidget(EosynApp(state: state, ai: AiSummaries(await SharedPreferences.getInstance(), keys: MemoryKeys())));
    await tester.runAsync(() async {
      await state.init();
      await state.refresh();
    });
    await tester.pumpAndSettle();
    expect(find.text('OpenAI ships a new reasoning model'), findsOneWidget);
    expect(find.text('All news'), findsWidgets);
    // The logo and name sit at the top of the sidebar.
    expect(find.descendant(of: find.byType(Sidebar), matching: find.text('Eosyn')), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(Sidebar),
            matching: find.byWidgetPredicate(
                (w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName == 'assets/eosyn_icon.png')),
        findsOneWidget);
    expect(find.byTooltip('Official: published by the company itself'), findsOneWidget);
    // Switch Podcasts off from the sidebar: the podcast story leaves All news.
    await tester.tap(find.byType(MiniSwitch).last);
    await tester.pumpAndSettle();
    expect(find.text('Lex Fridman interviews a researcher'), findsNothing);
    // Click the Startups row: only startup stories.
    await tester.tap(find.text('Startups & Business'));
    await tester.pumpAndSettle();
    // Short pages start at the top, just under the toolbar.
    expect(tester.getTopLeft(find.byType(LeadStory)).dy, toolbarHeight + 8);
    expect(find.text('AI startup raises \$50M'), findsOneWidget);
    expect(find.text('OpenAI ships a new reasoning model'), findsNothing);
    state.dispose();
  });

  test('front page: lead has a photo, and every story appears once', () {
    NewsItem story(int n, {bool photo = false, bool podcast = false}) => NewsItem.fromJson({
          ...item('$n', 'Story $n', [podcast ? 'podcasts' : 'updates']),
          'image': photo ? 'https://example.com/$n.jpg' : null,
        });
    final items = [
      story(0, photo: true, podcast: true),
      for (var n = 1; n < 9; n++) story(n, photo: n == 3),
      story(9, podcast: true),
    ];
    final s = FrontPageStories(items);
    expect(s.lead.id, '3');
    expect(s.beside.map((i) => i.id), ['1', '2', '4', '5', '6']);
    expect(s.podcasts.map((i) => i.id), ['0', '9']);
    expect({s.lead, ...s.beside, ...s.podcasts, ...s.more}, items.toSet());
    expect(FrontPageStories([story(1)]).lead.id, '1');
  });

  Future<AppState> pumpApp(WidgetTester tester, {Size size = const Size(1120, 760), int status = 200}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = await makeState(status: status);
    await tester.pumpWidget(EosynApp(state: state, ai: AiSummaries(await SharedPreferences.getInstance(), keys: MemoryKeys())));
    await tester.runAsync(() async {
      await state.init();
      await state.refresh();
    });
    await tester.pumpAndSettle();
    return state;
  }

  testWidgets('clicking and Return open the article', (tester) async {
    final opened = <String>[];
    openLinkOverride = (uri) async => opened.add('$uri');
    addTearDown(() => openLinkOverride = null);
    final state = await pumpApp(tester);
    await tester.tap(find.text('AI startup raises \$50M'));
    expect(opened, ['https://example.com/b']);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown); // focuses the lead story
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(opened.last, 'https://example.com/a');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight); // on to the stories beside it
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(opened.last, isNot('https://example.com/a'));
    state.dispose();
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('Show more opens the details in place, Show less closes them', (tester) async {
    final opened = <String>[];
    openLinkOverride = (uri) async => opened.add('$uri');
    addTearDown(() => openLinkOverride = null);
    Future<void> pump(Map<String, dynamic> extra) => tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: const [Palette.light]),
        home: Scaffold(
            body: SingleChildScrollView(
                child: StoryRow(item: NewsItem.fromJson({...item('a', 'Title', ['updates']), ...extra}))))));

    await pump({}); // a short summary with nothing to add has no button
    expect(find.text('Show more'), findsNothing);
    await pump({'summary': 'A long summary. ' * 60}); // a cut one does, even without details
    expect(find.text('Show more'), findsOneWidget);
    await pump({'details': 'First part.\n\nSecond part.'});
    expect(find.text('First part.'), findsNothing);
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(find.text('First part.'), findsOneWidget);
    expect(find.text('Second part.'), findsOneWidget);
    expect(opened, isEmpty);
    await tester.tap(find.text('Read full article'));
    expect(opened, ['https://example.com/a']);
    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();
    expect(find.text('First part.'), findsNothing);
  });

  testWidgets('search: shortcut, no results, clear', (tester) async {
    final state = await pumpApp(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No results for “zzz”'), findsOneWidget);
    await tester.tap(find.text('Clear search'));
    await tester.pumpAndSettle();
    expect(state.query, '');
    expect(find.text('OpenAI ships a new reasoning model'), findsOneWidget);
    state.dispose();
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('all categories off, then all on again', (tester) async {
    final state = await pumpApp(tester);
    for (final c in defaultCategories) {
      state.toggle(c.id);
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('Turn all on'));
    await tester.pumpAndSettle();
    expect(state.enabled, hasLength(5));
    expect(find.text('OpenAI ships a new reasoning model'), findsOneWidget);
    state.dispose();
  });

  testWidgets('first launch without a connection offers to try again', (tester) async {
    final state = await pumpApp(tester, status: 500);
    expect(find.text('Can’t load the news'), findsOneWidget);
    expect(find.text('Try again'), findsWidgets);
    expect(find.text('0'), findsNothing); // counts are unknown, not zero
    state.dispose();
  });

  testWidgets('smallest and large windows fit without overflow', (tester) async {
    for (final size in const [Size(820, 560), Size(1900, 1200)]) {
      final state = await pumpApp(tester, size: size);
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(find.text('Today in AI')).dx, tester.getTopLeft(find.byType(LeadStory)).dx);
      expect(find.text('OpenAI ships a new reasoning model'), findsOneWidget);
      state.dispose();
      await tester.pumpWidget(const SizedBox());
    }
  });
}
