import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'news_repository.dart';

/// App-wide state: the feed and the five toggles.
class AppState extends ChangeNotifier {
  AppState(this._prefs, this._repo) {
    // Load saved settings and cached news synchronously, so the first frame
    // already shows the user's toggles and yesterday's news.
    enabled = (_prefs.getStringList(_enabledKey) ?? defaultCategories.map((c) => c.id).toList()).toSet();
    feed = _repo.loadCached();
  }

  static const _enabledKey = 'eosyn.enabled';
  static const refreshEvery = Duration(minutes: 30);

  final SharedPreferences _prefs;
  final NewsRepository _repo;

  NewsFeed? feed;
  bool loading = false;
  String? error;
  late final Set<String> enabled;

  /// null = "All news" (every enabled category); otherwise one category.
  String? selected;
  String query = '';
  Timer? _timer;
  Future<void>? _inflight;

  List<NewsCategory> get categories => feed?.categories ?? defaultCategories;

  /// Items for the current view, best first: one category if selected,
  /// otherwise every switched-on category; then filtered by the search box.
  List<NewsItem> get visibleItems {
    final items = feed?.items ?? const <NewsItem>[];
    final sel = selected;
    final q = query.trim().toLowerCase();
    return items.where((i) {
      final inView = sel != null ? i.categories.contains(sel) : i.categories.any(enabled.contains);
      if (!inView) return false;
      if (q.isEmpty) return true;
      return i.title.toLowerCase().contains(q) ||
          i.summary.toLowerCase().contains(q) ||
          i.source.toLowerCase().contains(q) ||
          (i.company ?? '').toLowerCase().contains(q);
    }).toList();
  }

  /// Number of stories shown under "All news" (ignores the search box).
  int get allCount =>
      feed?.items.where((i) => i.categories.any(enabled.contains)).length ?? 0;

  void select(String? categoryId) {
    selected = categoryId;
    notifyListeners();
  }

  void setQuery(String value) {
    query = value;
    notifyListeners();
  }

  int countFor(String categoryId) => feed?.items.where((i) => i.categories.contains(categoryId)).length ?? 0;

  Future<void> init() async {
    unawaited(refresh());
    _timer = Timer.periodic(refreshEvery, (_) => refresh());
  }

  /// Downloads the latest news. Calls made while a download is running
  /// wait for that same download instead of starting another.
  Future<void> refresh() => _inflight ??= _refresh().whenComplete(() => _inflight = null);

  Future<void> _refresh() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      feed = await _repo.fetch();
    } catch (e) {
      error = e is NewsException ? e.message : 'Could not reach the news server. Showing saved news.';
      debugPrint('refresh failed: $e');
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void toggle(String categoryId) {
    if (enabled.contains(categoryId)) {
      enabled.remove(categoryId);
    } else {
      enabled.add(categoryId);
    }
    _prefs.setStringList(_enabledKey, enabled.toList());
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
