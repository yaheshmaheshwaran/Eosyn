import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;

import '../models.dart';

/// Reads the page behind a story, so the AI has more than the short feed text.
class ArticleReader {
  ArticleReader({http.Client? client}) : _http = client ?? http.Client();

  static const _limit = 8000;

  final http.Client _http;

  /// The article's sentences, or '' when the page can't be read.
  Future<String> read(NewsItem item) async {
    final uri = Uri.tryParse(item.url);
    // A video page has no article; its description is already in the feed.
    if (item.isPodcast || uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) return '';
    try {
      final resp = await _http
          .get(uri, headers: const {'User-Agent': 'Mozilla/5.0 (compatible; Eosyn/1.0; desktop news reader)'})
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode != 200 || !(resp.headers['content-type'] ?? '').contains('html')) return '';
      return extract(resp.body);
    } catch (_) {
      return '';
    }
  }

  static String extract(String page) {
    final doc = html.parse(page);
    for (final e in doc.querySelectorAll('script, style, noscript, nav, header, footer, aside, form, figure')) {
      e.remove();
    }
    String sentences(Element? root) => [
      for (final p in root?.querySelectorAll('p, li') ?? const <Element>[])
        if (p.text.trim().length >= 50) p.text.replaceAll(RegExp(r'\s+'), ' ').trim(),
    ].join('\n');
    var text = '';
    for (final root in [...doc.querySelectorAll('article'), ...doc.querySelectorAll('main')]) {
      final t = sentences(root);
      if (t.length > text.length) text = t;
    }
    if (text.length < 400) text = sentences(doc.body);
    return text.length > _limit ? text.substring(0, _limit) : text;
  }
}
