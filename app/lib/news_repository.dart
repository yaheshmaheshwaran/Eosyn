import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Where the pipeline publishes news. Override for local testing with:
///   flutter run -d macos --dart-define=NEWS_URL=http://localhost:8000/news.json
const newsUrl = String.fromEnvironment(
  'NEWS_URL',
  defaultValue: 'https://yaheshmaheshwaran.github.io/Eosyn/news.json',
);

class NewsRepository {
  NewsRepository(this._prefs, {http.Client? client, this.url = newsUrl}) : _client = client ?? http.Client();

  static const _cacheKey = 'eosyn.cache.news';

  final SharedPreferences _prefs;
  final http.Client _client;
  final String url;

  /// Last successfully downloaded feed, so the app works offline and opens instantly.
  NewsFeed? loadCached() {
    final raw = _prefs.getString(_cacheKey);
    if (raw == null) return null;
    try {
      return NewsFeed.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<NewsFeed> fetch() async {
    final uri = Uri.parse(url).replace(queryParameters: {
      // Avoid stale copies from caches between us and GitHub Pages.
      't': (DateTime.now().millisecondsSinceEpoch ~/ 60000).toString(),
    });
    final resp = await _client.get(uri).timeout(const Duration(seconds: 20));
    if (resp.statusCode != 200) {
      throw NewsException(resp.statusCode == 404
          ? 'News feed not published yet (404). Run the "Update news" workflow on GitHub.'
          : 'Server returned HTTP ${resp.statusCode}.');
    }
    final body = utf8.decode(resp.bodyBytes);
    final feed = NewsFeed.fromJson(jsonDecode(body) as Map<String, dynamic>);
    await _prefs.setString(_cacheKey, body);
    return feed;
  }
}

class NewsException implements Exception {
  NewsException(this.message);
  final String message;
  @override
  String toString() => message;
}
