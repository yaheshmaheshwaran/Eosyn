import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import 'sidebar.dart';
import 'story_row.dart';
import 'theme.dart';

/// Main window: sidebar on the left, stories on the right (like Mail or Apple News).
class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Sidebar(state: state),
        Expanded(child: _StoryPane(state: state)),
      ]),
    );
  }
}

class _StoryPane extends StatelessWidget {
  const _StoryPane({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final items = state.visibleItems;
    final sel = state.selected;
    final title = sel == null
        ? 'All news'
        : state.categories.firstWhere((c) => c.id == sel, orElse: () => NewsCategory(id: sel, name: sel)).name;
    final showCategories = sel == null ? state.enabled : {sel};

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 40), // transparent title bar: drag here to move the window
      Padding(
        padding: const EdgeInsets.fromLTRB(28, 0, 24, 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (sel != null) ...[
                  Icon(CategoryStyle.of(sel).icon, size: 24, color: CategoryStyle.of(sel).color),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(title,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: p.text, letterSpacing: -0.5)),
                ),
              ]),
              const SizedBox(height: 2),
              Text('${todayLabel()} · ${items.length} ${items.length == 1 ? 'story' : 'stories'}',
                  style: TextStyle(fontSize: 13, color: p.secondary)),
            ]),
          ),
          _SearchField(state: state),
        ]),
      ),
      Divider(height: 0.5, thickness: 0.5, color: p.hairline),
      Expanded(
        child: items.isEmpty
            ? _Empty(state: state)
            : ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: items.length,
                separatorBuilder: (_, _) => Padding(
                  padding: const EdgeInsets.only(left: 90, right: 28),
                  child: Divider(height: 0.5, thickness: 0.5, color: p.hairline),
                ),
                itemBuilder: (_, i) => Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 860),
                    child: StoryRow(item: items[i], showCategories: showCategories),
                  ),
                ),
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
      width: 230,
      height: 30,
      child: TextField(
        onChanged: state.setQuery,
        style: TextStyle(fontSize: 13, color: p.text),
        cursorHeight: 15,
        decoration: InputDecoration(
          isDense: true,
          hintText: 'Search',
          hintStyle: TextStyle(fontSize: 13, color: p.tertiary),
          prefixIcon: Icon(Icons.search_rounded, size: 16, color: p.secondary),
          prefixIconConstraints: const BoxConstraints(minWidth: 30),
          filled: true,
          fillColor: p.field,
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: p.accent.withValues(alpha: 0.6))),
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
    } else {
      icon = Icons.inbox_rounded;
      title = 'Nothing here right now';
      body = 'New stories arrive every few hours.';
    }
    return Center(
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
    );
  }
}
