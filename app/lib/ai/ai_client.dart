import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'providers.dart';

/// A problem worth showing to the user, already in plain words.
class AiException implements Exception {
  const AiException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Everything needed to reach a model.
class AiConnection {
  const AiConnection({required this.provider, required this.key, this.model = '', this.customUrl = ''});

  final AiProvider provider;
  final String key;
  final String model;
  final String customUrl;

  AiConnection withModel(String m) => AiConnection(provider: provider, key: key, model: m, customUrl: customUrl);

  /// The service's address. Plain http is only allowed for this computer, so a key never travels unprotected.
  Uri endpoint(String path) {
    if (!provider.isCustom) return Uri.parse('${provider.baseUrl}/$path');
    final base = customUrl.trim().replaceFirst(RegExp(r'/(chat/completions)?/*$'), '');
    final uri = Uri.tryParse(base);
    if (uri == null || uri.host.isEmpty || !(uri.isScheme('https') || uri.isScheme('http'))) {
      throw const AiException('Enter the service address, for example https://example.com/v1.');
    }
    if (uri.isScheme('http') && !const {'localhost', '127.0.0.1', '::1'}.contains(uri.host)) {
      throw const AiException('Use an https address. Plain http would send your key unprotected.');
    }
    return Uri.parse('$base/$path');
  }
}

/// Talks to the user's AI service, directly from this computer.
class AiClient {
  AiClient({http.Client? client}) : _http = client ?? http.Client();

  final http.Client _http;

  static final _notForText = RegExp(
    r'embed|whisper|tts|speech|audio|image|imagen|dall-e|moderation|guard|realtime|transcri|veo|lyria|sora|video|ocr|babbage|davinci|orpheus|-live',
    caseSensitive: false,
  );

  Map<String, String> _headers(AiConnection c) => {
    'Content-Type': 'application/json',
    if (c.provider.claude) ...{
      'x-api-key': c.key,
      'anthropic-version': '2026-10-21',
    } else if (c.key.isNotEmpty)
      'Authorization': 'Bearer ${c.key}',
  };

  /// The text models this key can use.
  Future<List<String>> models(AiConnection c) async {
    final request = http.Request('GET', c.endpoint(c.provider.claude ? 'models?limit=1000' : 'models'))
      ..headers.addAll(_headers(c));
    final data = await _send(request, c, const Duration(seconds: 20));
    final rows = data is Map ? data['data'] : null;
    if (rows is! List) return const [];
    return [
      for (final row in rows)
        if (row is Map && row['id'] is String) (row['id'] as String).replaceFirst(RegExp('^models/'), ''),
    ].where((id) => !_notForText.hasMatch(id)).toList();
  }

  /// Sends one instruction with one text and returns the answer. Without a [limit] it waits as long as it takes.
  Future<String> ask(
    AiConnection c, {
    required String system,
    required String text,
    Duration? limit = const Duration(seconds: 120),
  }) async {
    final claude = c.provider.claude;
    final request = http.Request('POST', c.endpoint(claude ? 'messages' : 'chat/completions'))..headers.addAll(_headers(c));
    if (claude) {
      // These models may decline a topic; Claude then answers with a suitable other model.
      final fallback = RegExp(r'^claude-(opus|sonnet|fable)-5-[1-9]$|^claude-opus-5$').hasMatch(c.model);
      if (fallback) request.headers['anthropic-beta'] = 'server-side-fallback-2026-07-01';
      request.body = jsonEncode({
        'model': c.model,
        'max_tokens': 16000,
        'system': system,
        if (fallback) 'fallbacks': 'default',
        'messages': [
          {'role': 'user', 'content': text},
        ],
      });
    } else {
      request.body = jsonEncode({
        'model': c.model,
        'messages': [
          {'role': 'system', 'content': system},
          {'role': 'user', 'content': text},
        ],
      });
    }
    final data = await _send(request, c, limit);
    final answer = claude ? _claudeText(data) : _openAiText(data);
    if (answer.trim().isEmpty) throw const AiException('The AI sent an empty answer. Try again, or choose another model.');
    return answer.trim();
  }

  static String _claudeText(Object? data) {
    if (data is! Map) return '';
    if (data['stop_reason'] == 'refusal') throw const AiException('The AI declined to summarize this story.');
    if (data['stop_reason'] == 'max_tokens') throw const AiException('The answer was cut off. Try again.');
    final blocks = data['content'];
    return blocks is! List
        ? ''
        : [
            for (final b in blocks)
              if (b is Map && b['type'] == 'text') b['text'],
          ].join();
  }

  static String _openAiText(Object? data) {
    final choices = data is Map ? data['choices'] : null;
    final first = choices is List && choices.isNotEmpty ? choices.first : null;
    final message = first is Map ? first['message'] : null;
    final content = message is Map ? message['content'] : null;
    if (content is List) {
      return [
        for (final p in content)
          if (p is Map && p['text'] is String) p['text'],
      ].join();
    }
    // Some open models put their reasoning in front of the answer.
    return content is String ? content.replaceFirst(RegExp(r'^\s*<think>.*?</think>', dotAll: true), '') : '';
  }

  Future<Object?> _send(http.Request request, AiConnection c, Duration? limit) async {
    request.followRedirects = false; // never carry the key to another site
    final http.Response resp;
    try {
      // The limit covers the whole wait, also when the service never starts to answer.
      final answer = _http.send(request).then(http.Response.fromStream);
      resp = await (limit == null ? answer : answer.timeout(limit));
    } on TimeoutException {
      throw AiException('${c.provider.name} took too long to answer. Try again.');
    } catch (_) {
      throw AiException('Can’t reach ${c.provider.isCustom ? request.url.host : c.provider.name}. Check your connection.');
    }
    Object? data;
    try {
      data = jsonDecode(utf8.decode(resp.bodyBytes));
    } catch (_) {
      data = null;
    }
    if (resp.statusCode == 200 && data != null) return data;
    throw AiException(explain(resp.statusCode, data, c));
  }

  /// Turns an error answer into one sentence on what to do, plus the service's own words.
  static String explain(int status, Object? data, AiConnection c) {
    final body = data is List && data.isNotEmpty ? data.first : data;
    final error = body is Map ? (body['error'] ?? body['message'] ?? body['detail']) : null;
    var said = '${error is Map ? error['message'] ?? '' : error ?? ''}'.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (c.key.isNotEmpty) said = said.replaceAll(c.key, '…');
    if (said.length > 160) said = '${said.substring(0, 160)}…';
    final low = said.toLowerCase();
    final name = c.provider.isCustom ? 'The service' : c.provider.name;
    final what = switch (status) {
      _ when low.contains('free tier') && (low.contains('not available') || low.contains('unavailable')) =>
        '$name doesn’t offer free use for this key’s project. Set up billing there, or choose another service, such as Groq.',
      _ when low.contains('credit') || low.contains('billing') || low.contains('insufficient') || status == 402 =>
        'This key has no credit left. Add credit on the $name site.',
      401 => '$name did not accept this key. Check that you copied all of it and chose the right service.',
      400 when low.contains('api key') =>
        '$name did not accept this key. Check that you copied all of it and chose the right service.',
      403 => 'This key is not allowed to do that. Check its permissions.',
      404 => 'Not found. Check the model${c.provider.isCustom ? ' and the address' : ''}.',
      429 => 'The limit of this key is reached. Wait a minute, or check your quota.',
      >= 500 => '$name is busy right now. Try again soon.',
      _ => '$name could not do this (error $status).',
    };
    return said.isEmpty ? what : '$what\n“$said”';
  }
}
