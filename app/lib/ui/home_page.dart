import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import 'parts.dart';
import 'sidebar.dart';
import 'story_row.dart';
import 'theme.dart';

/// Main window: sidebar on the left; header, summary cards and stories on the right.
class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Sidebar(state: state),
        Expanded(child: _Content(state: state)),
      ]),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final items = state.visibleItems;
    final sel = state.selected;
    final title = sel == null
        ? 'Today in AI'
        : state.categories.firstWhere((c) => c.id == sel, orElse: () => NewsCategory(id: sel, name: sel)).name;
    final showCategories = sel == null ? state.enabled : {sel};
    final showCards = sel == null && state.query.trim().isEmpty && state.feed != null;

    return CustomScrollView(slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(36, 46, 36, 0), // top: transparent title bar
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(todayLabel(), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: p.secondary)),
                  const SizedBox(height: 2),
                  Row(children: [
                    if (sel != null) ...[
                      Icon(CategoryStyle.of(sel).icon, size: 26, color: CategoryStyle.of(sel).color(context)),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(title,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.9, color: p.text)),
                    ),
                  ]),
                ]),
              ),
              _SearchField(state: state),
            ]),
            if (showCards) ...[
              const SizedBox(height: 24),
              _StatRow(state: state),
            ],
            const SizedBox(height: 28),
            Row(children: [
              Text(sel == null ? 'Top stories' : '${items.length} ${items.length == 1 ? 'story' : 'stories'}',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: p.text)),
              const Spacer(),
              Segmented(
                labels: const ['All', 'Today'],
                index: state.todayOnly ? 1 : 0,
                onChanged: (i) => state.setTodayOnly(i == 1),
              ),
            ]),
            const SizedBox(height: 12),
          ]),
        ),
      ),
      if (items.isEmpty)
        SliverFillRemaining(hasScrollBody: false, child: _Empty(state: state))
      else
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 32),
          sliver: SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: p.hairline, width: 0.5),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: p.isDark ? 0.25 : 0.04), blurRadius: 20, offset: const Offset(0, 8)),
                ],
              ),
              child: Column(children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 70, right: 16),
                      child: Divider(height: 1, thickness: 0.5, color: p.hairline),
                    ),
                  StoryRow(item: items[i], showCategories: showCategories),
                ],
              ]),
            ),
          ),
        ),
    ]);
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    const day = Duration(hours: 24);
    const week = Duration(days: 7);
    final today = state.countWithin(day);
    final last6h = state.countWithin(const Duration(hours: 6));
    final models = state.countWithin(week, category: 'models');
    final modelsToday = state.countWithin(day, category: 'models');
    final deals = state.countWithin(week, category: 'startups');
    final dealsToday = state.countWithin(day, category: 'startups');
    return Row(children: [
      Expanded(
        child: StatCard(
          title: 'Stories today',
          value: today,
          delta: '+$last6h',
          featured: true,
          onOpen: () => state.setTodayOnly(true),
          chart: Sparkline(values: state.histogram(span: day, bins: 12), color: Colors.white, width: 110),
        ),
      ),
      const SizedBox(width: 16),
      Expanded(
        child: StatCard(
          title: 'New models',
          value: models,
          delta: '+$modelsToday',
          onOpen: () => state.select('models'),
          chart: TickBars(values: state.histogram(span: week, bins: 7, category: 'models'), color: p.text, width: 110),
        ),
      ),
      const SizedBox(width: 16),
      Expanded(
        child: StatCard(
          title: 'Startups & business',
          value: deals,
          delta: '+$dealsToday',
          onOpen: () => state.select('startups'),
          chart: Sparkline(values: state.histogram(span: week, bins: 7, category: 'startups'), color: p.text, width: 110),
        ),
      ),
    ]);
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      width: 260,
      height: 34,
      child: TextField(
        onChanged: state.setQuery,
        style: TextStyle(fontSize: 13.5, color: p.text),
        cursorHeight: 15,
        decoration: InputDecoration(
          isDense: true,
          hintText: 'Search news, companies, people',
          hintStyle: TextStyle(fontSize: 13, color: p.tertiary),
          prefixIcon: Icon(Icons.search_rounded, size: 17, color: p.secondary),
          prefixIconConstraints: const BoxConstraints(minWidth: 34),
          filled: true,
          fillColor: p.card,
          contentPadding: const EdgeInsets.symmetric(vertical: 9),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: BorderSide(color: p.hairline)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(11), borderSide: BorderSide(color: p.accent.withValues(alpha: 0.7), width: 1.2)),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final IconData icon;
    final String title;
    final String body;
    if (state.feed == null && state.loading) {
      icon = Icons.downloading_rounded;
      title = 'Loading the latest AI news…';
      body = '';
    } else if (state.feed == null) {
      icon = Icons.cloud_off_rounded;
      title = 'No news yet';
      body = state.error ?? 'Check your internet connection.';
    } else if (state.query.trim().isNotEmpty) {
      icon = Icons.search_off_rounded;
      title = 'No results for "${state.query.trim()}"';
      body = 'Try a different word, or clear the search.';
    } else if (state.selected == null && state.enabled.isEmpty) {
      icon = Icons.toggle_off_outlined;
      title = 'All categories are switched off';
      body = 'Switch one on in the sidebar.';
    } else if (state.todayOnly) {
      icon = Icons.schedule_rounded;
      title = 'Nothing new in the last 24 hours';
      body = 'Choose All to see the past few days.';
    } else {
      icon = Icons.inbox_rounded;
      title = 'Nothing here right now';
      body = 'New stories arrive every few hours.';
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 60),
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 40, color: p.tertiary),
          const SizedBox(height: 12),
          Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text)),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 4),
            SizedBox(
              width: 340,
              child: Text(body, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: p.secondary, height: 1.4)),
            ),
          ],
          if (state.feed == null && !state.loading) ...[
            const SizedBox(height: 14),
            OutlinedButton(onPressed: state.refresh, child: const Text('Try again')),
          ],
        ]),
      ),
    );
  }
}
