/// Data model for news.json (version 1), published by the pipeline.
class NewsCategory {
  const NewsCategory({required this.id, required this.name});

  final String id;
  final String name;

  factory NewsCategory.fromJson(Map<String, dynamic> j) =>
      NewsCategory(id: j['id'] as String, name: j['name'] as String);
}

class CoverageRef {
  const CoverageRef({required this.source, required this.url});

  final String source;
  final String url;

  factory CoverageRef.fromJson(Map<String, dynamic> j) =>
      CoverageRef(source: j['source'] as String? ?? '', url: j['url'] as String? ?? '');
}

class NewsItem {
  const NewsItem({
    required this.id,
    required this.title,
    required this.url,
    required this.source,
    required this.trust,
    required this.published,
    required this.categories,
    required this.leaders,
    required this.summary,
    required this.summaryBy,
    required this.score,
    required this.alsoCoveredBy,
    this.details = '',
    this.image,
    this.logo,
    this.logoName = '',
    this.company,
  });

  final String id;
  final String title;
  final String url;
  final String source;
  final String trust; // primary | press | community
  final DateTime published;
  final List<String> categories;
  final List<String> leaders;
  final String summary;
  final String details; // longer text for "Show more"; paragraphs split by blank lines, may be empty
  final String summaryBy; // gemini | groq | excerpt
  final double score;
  final List<CoverageRef> alsoCoveredBy;
  final String? image;
  final String? logo; // company logo, or the video thumbnail for podcasts
  final String logoName; // used for the letter fallback when the logo can't load
  final String? company;

  bool get isPrimary => trust == 'primary';
  bool get isPodcast => categories.contains('podcasts');
  bool get isAiSummary => summaryBy == 'gemini' || summaryBy == 'groq';

  factory NewsItem.fromJson(Map<String, dynamic> j) => NewsItem(
        id: j['id'] as String,
        title: j['title'] as String? ?? '',
        url: j['url'] as String? ?? '',
        source: j['source'] as String? ?? '',
        trust: j['trust'] as String? ?? 'press',
        published: DateTime.tryParse(j['published'] as String? ?? '')?.toUtc() ?? DateTime.now().toUtc(),
        categories: List<String>.from(j['categories'] as List? ?? const []),
        leaders: List<String>.from(j['leaders'] as List? ?? const []),
        summary: j['summary'] as String? ?? '',
        details: j['details'] as String? ?? '',
        summaryBy: j['summary_by'] as String? ?? 'excerpt',
        score: (j['score'] as num?)?.toDouble() ?? 0,
        alsoCoveredBy: (j['also_covered_by'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(CoverageRef.fromJson)
            .toList(),
        image: j['image'] as String?,
        logo: j['logo'] as String?,
        logoName: j['logo_name'] as String? ?? j['source'] as String? ?? '',
        company: j['company'] as String?,
      );
}

class NewsFeed {
  const NewsFeed({required this.generatedAt, required this.categories, required this.items});

  final DateTime generatedAt;
  final List<NewsCategory> categories;
  final List<NewsItem> items;

  factory NewsFeed.fromJson(Map<String, dynamic> j) {
    final version = j['version'];
    if (version != 1) {
      throw FormatException('Unsupported news.json version: $version');
    }
    return NewsFeed(
      generatedAt: DateTime.tryParse(j['generated_at'] as String? ?? '')?.toUtc() ?? DateTime.now().toUtc(),
      categories: (j['categories'] as List).cast<Map<String, dynamic>>().map(NewsCategory.fromJson).toList(),
      items: (j['items'] as List).cast<Map<String, dynamic>>().map(NewsItem.fromJson).toList(),
    );
  }
}

/// The five toggles, in display order, with short labels.
/// Used before the first feed is loaded and as a fallback.
const defaultCategories = [
  NewsCategory(id: 'updates', name: 'AI Updates'),
  NewsCategory(id: 'leaders', name: 'Industry Leaders'),
  NewsCategory(id: 'models', name: 'New Models'),
  NewsCategory(id: 'startups', name: 'Startups & Business'),
  NewsCategory(id: 'podcasts', name: 'Podcasts'),
];

const shortCategoryNames = {
  'updates': 'Updates',
  'leaders': 'Leaders',
  'models': 'Models',
  'startups': 'Startups',
  'podcasts': 'Podcasts',
};
