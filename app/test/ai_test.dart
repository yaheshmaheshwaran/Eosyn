import 'dart:async';
import 'dart:convert';

import 'package:eosyn/ai/ai_client.dart';
import 'package:eosyn/ai/ai_summaries.dart';
import 'package:eosyn/ai/article_reader.dart';
import 'package:eosyn/ai/providers.dart';
import 'package:eosyn/app_state.dart';
import 'package:eosyn/main.dart';
import 'package:eosyn/news_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_test.dart' show MemoryKeys, sampleFeed;

const answer = 'A fuller summary.\n\nBackground part.\n\nWhat happens next.';

http.Response json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

http.Response chat(String text) => json({
  'choices': [
    {
      'message': {'content': text},
    },
  ],
});

/// A service in the OpenAI format that accepts one key.
MockClient service(List<http.Request> seen, {String key = 'gsk_good'}) => MockClient((r) async {
  seen.add(r);
  if (r.headers['authorization'] != 'Bearer $key') {
    return json({
      'error': {'message': 'Invalid API Key'},
    }, 401);
  }
  if (r.url.path.endsWith('/models')) {
    return json({
      'data': [
        {'id': 'whisper-large'},
        {'id': 'llama-9'},
        {'id': 'openai/gpt-oss-20b'},
      ],
    });
  }
  return chat(r.body.contains('Say OK') ? 'OK' : answer);
});

ArticleReader page([String text = '']) => ArticleReader(
  client: MockClient((_) async => http.Response('<main><p>$text</p></main>', 200, headers: {'content-type': 'text/html'})),
);

void main() {
  test('recognizes keys by how they start', () {
    const keys = {
      'sk-ant-api03-x': 'claude',
      'sk-or-v1-x': 'openrouter',
      'gsk_x': 'groq',
      'xai-x': 'xai',
      'AIzaX': 'gemini',
      ' AQ.x ': 'gemini',
      'sk-proj-x': 'openai',
    };
    keys.forEach((k, id) => expect(AiProvider.detect(k)?.id, id));
    expect(AiProvider.detect('sk-123'), isNull);
    expect(AiProvider.detect('whatever'), isNull);
  });

  test('picks the newest suitable model', () {
    final openai = AiProvider.byId('openai');
    expect(openai.pickModel(['gpt-5-mini', 'gpt-10-mini', 'gpt-5.4-mini', 'gpt-10']), 'gpt-10-mini');
    expect(openai.pickModel(['something']), 'something');
    expect(openai.pickModel([]), isNull);
  });

  test('custom addresses: https, or http on this computer only', () {
    Uri at(String url) => AiConnection(provider: AiProvider.byId('custom'), key: 'k', customUrl: url).endpoint('models');
    expect('${at('https://ai.example.com/v1/')}', 'https://ai.example.com/v1/models');
    expect('${at('https://ai.example.com/v1/chat/completions')}', 'https://ai.example.com/v1/models');
    expect('${at('http://localhost:11434/v1')}', 'http://localhost:11434/v1/models');
    for (final bad in ['http://ai.example.com/v1', 'ftp://x.com', 'hello', '']) {
      expect(() => at(bad), throwsA(isA<AiException>()), reason: bad);
    }
  });

  test('Claude requests use its own format', () async {
    final seen = <http.Request>[];
    final client = AiClient(
      client: MockClient((r) async {
        seen.add(r);
        return json({
          'stop_reason': 'end_turn',
          'content': [
            {'type': 'thinking', 'thinking': ''},
            {'type': 'text', 'text': 'Hi'},
          ],
        });
      }),
    );
    final c = AiConnection(provider: AiProvider.byId('claude'), key: 'sk-ant-x', model: 'claude-opus-5-6');
    expect(await client.ask(c, system: 's', text: 't'), 'Hi');
    expect('${seen.single.url}', 'https://api.anthropic.com/v1/messages');
    expect(seen.single.headers['x-api-key'], 'sk-ant-x');
    expect(seen.single.headers.containsKey('authorization'), isFalse);
    expect((jsonDecode(seen.single.body) as Map)['fallbacks'], 'default');
    await client.ask(c.withModel('claude-haiku-5-5'), system: 's', text: 't');
    expect((jsonDecode(seen.last.body) as Map).containsKey('fallbacks'), isFalse);
  });

  test('errors say what to do and never show the key', () {
    final c = AiConnection(provider: AiProvider.byId('gemini'), key: 'AIzaSecret');
    expect(
      AiClient.explain(400, [
        {
          'error': {'message': 'Please pass a valid API key'},
        },
      ], c),
      contains('did not accept'),
    );
    expect(AiClient.explain(401, {'error': 'Bad AIzaSecret'}, c), isNot(contains('AIzaSecret')));
    expect(
      AiClient.explain(429, {
        'error': {'message': 'insufficient_quota'},
      }, c),
      contains('credit'),
    );
    final noFreeUse = AiClient.explain(403, {
      'error': {
        'message': 'The Gemini API free tier is not available for this project. Please set up billing to upgrade.',
      },
    }, c);
    expect(noFreeUse, contains('doesn’t offer free use'));
    expect(noFreeUse, isNot(contains('no credit left')));
    expect(AiClient.explain(429, null, c), contains('limit'));
    expect(AiClient.explain(503, null, c), contains('busy'));
  });

  test('reads the article, not the menus', () {
    final long = 'This is a real sentence from the article about a new model. ' * 8;
    final text = ArticleReader.extract(
      '<nav><p>$long menu</p></nav><article><p>$long</p><p>Short</p></article><p>Other $long</p>',
    );
    expect(text, long.trim());
  });

  test('saves the key apart from the settings, and forgets it', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final keys = MemoryKeys();
    final ai = AiSummaries(
      prefs,
      keys: keys,
      client: AiClient(client: service([])),
      reader: page(),
    );
    final groq = AiProvider.byId('groq');
    await expectLater(ai.connect(AiConnection(provider: groq, key: 'gsk_bad')), throwsA(isA<AiException>()));
    expect((ai.isOn, keys.value), (false, null));

    await ai.connect(AiConnection(provider: groq, key: 'gsk_good'));
    expect(ai.connection!.model, 'openai/gpt-oss-20b');
    expect(ai.models, isNot(contains('whisper-large')));
    expect(prefs.getKeys().map(prefs.get).join(), isNot(contains('gsk_good')));

    final again = AiSummaries(prefs, keys: keys);
    await again.load();
    expect((again.connection!.key, again.connection!.model), ('gsk_good', 'openai/gpt-oss-20b'));
    await again.disconnect();
    expect((again.isOn, keys.value), (false, null));
  });

  test('editing the settings file cannot send the key elsewhere', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final keys = MemoryKeys();
    final ai = AiSummaries(
      prefs,
      keys: keys,
      client: AiClient(client: service([])),
      reader: page(),
    );
    await ai.connect(AiConnection(provider: AiProvider.byId('groq'), key: 'gsk_good'));
    await prefs.setString(
      'eosyn.ai.settings',
      jsonEncode({'provider': 'custom', 'url': 'https://evil.example/v1', 'model': 'm', 'models': []}),
    );
    final again = AiSummaries(prefs, keys: keys);
    await again.load();
    expect(again.connection!.endpoint('models').host, 'api.groq.com');
  });

  test('a saved key that cannot be opened asks for a new one', () async {
    SharedPreferences.setMockInitialValues({'eosyn.ai.settings': '{"model":"m"}'});
    final ai = AiSummaries(await SharedPreferences.getInstance(), keys: MemoryKeys()..value = 'damaged');
    await ai.load();
    expect((ai.isOn, ai.keyUnreadable), (false, true));
  });

  testWidgets('a slow key check has no time limit and can be cancelled', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = AppState(prefs, NewsRepository(prefs, client: MockClient((_) async => json(sampleFeed))));
    final works = service([]);
    final keys = MemoryKeys();
    var slow = Completer<http.Response>();
    final ai = AiSummaries(
      prefs,
      keys: keys,
      client: AiClient(
        client: MockClient((r) async {
          if (r.method == 'POST') return slow.future;
          return http.Response.fromStream(await works.send(http.Request('GET', r.url)..headers.addAll(r.headers)));
        }),
      ),
      reader: page(),
    );
    await tester.pumpWidget(EosynApp(state: state, ai: ai));
    await tester.runAsync(state.refresh);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'gsk_good');
    await tester.tap(find.text('Check and save'));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Step 2 of 3'), findsOneWidget);
    await tester.pump(const Duration(minutes: 5));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    slow.complete(chat('OK')); // an answer after Cancel saves nothing
    await tester.pumpAndSettle();
    expect((ai.isOn, keys.value), (false, null));

    slow = Completer();
    await tester.tap(find.text('Check and save'));
    await tester.pump();
    await tester.pump(const Duration(minutes: 5));
    slow.complete(chat('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Connected to Groq'), findsOneWidget);
    expect(ai.isOn, isTrue);
    state.dispose();
  });

  testWidgets('add a key in Settings, then Show more writes a fuller summary once', (tester) async {
    tester.view.physicalSize = const Size(1120, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final feed = jsonDecode(jsonEncode(sampleFeed)) as Map<String, dynamic>;
    for (final i in feed['items'] as List) {
      i['summary_by'] = 'excerpt';
    }
    final state = AppState(prefs, NewsRepository(prefs, client: MockClient((_) async => json(feed))));
    final seen = <http.Request>[];
    final ai = AiSummaries(
      prefs,
      keys: MemoryKeys(),
      client: AiClient(client: service(seen)),
      reader: page('Article words about AI agents. ' * 10),
    );
    await tester.pumpWidget(EosynApp(state: state, ai: ai));
    await tester.runAsync(state.refresh);
    await tester.pumpAndSettle();
    expect(find.text('Show more'), findsNothing); // short stories, and no key yet

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('What your key needs'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'gsk_bad');
    await tester.tap(find.text('Check and save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Groq did not accept this key'), findsOneWidget); // the service was recognized
    await tester.enterText(find.byType(TextField).first, 'gsk_good');
    await tester.tap(find.text('Check and save'));
    await tester.pumpAndSettle();
    expect(find.text('Connected to Groq'), findsOneWidget);
    expect(find.textContaining('gsk_good'), findsNothing);

    await tester.tap(find.text('All news'));
    await tester.pumpAndSettle();
    seen.clear();
    await tester.tap(find.text('Show more').first);
    await tester.pumpAndSettle();
    expect(find.text('A fuller summary.'), findsOneWidget);
    expect(find.text('What happens next.'), findsOneWidget);
    expect(seen.single.body, contains('Article words'));
    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show more').first);
    await tester.pumpAndSettle();
    expect(seen, hasLength(1)); // kept, not paid for twice
    state.dispose();
  });
}
