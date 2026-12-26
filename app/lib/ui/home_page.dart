import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ai/ai_summaries.dart';
import '../app_state.dart';
import '../models.dart';
import 'front_page.dart';
import 'page_states.dart';
import 'parts.dart';
import 'settings_page.dart';
import 'sidebar.dart';
import 'theme.dart';

/// Main window: glass sidebar, and the front page under a floating toolbar.
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.state, required this.ai});

  final AppState state;
  final AiSummaries ai;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final _search = TextEditingController(text: widget.state.query);
  final _searchFocus = FocusNode();

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _search.clear();
    widget.state.setQuery('');
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final state = widget.state;
    final items = state.visibleItems;
    final Widget page;
    final String kind;
    if (state.showSettings) {
      kind = 'settings';
      page = SettingsPage(ai: widget.ai);
    } else if (items.isNotEmpty) {
      kind = 'news';
      page = FrontPage(items: items, onlyPodcasts: state.selected == 'podcasts');
    } else if (state.feed == null && (state.loading || state.error == null)) {
      kind = 'loading';
      page = const LoadingPage();
    } else {
      kind = 'empty';
      page = EmptyPage(state: state, onClearSearch: _clearSearch);
    }

    final mac = Theme.of(context).platform == TargetPlatform.macOS;
    SingleActivator command(LogicalKeyboardKey key) => SingleActivator(key, meta: mac, control: !mac);

    return CallbackShortcuts(
      bindings: {
        command(LogicalKeyboardKey.keyF): () {
          if (!state.showSettings) _searchFocus.requestFocus();
        },
        command(LogicalKeyboardKey.keyR): state.refresh,
        command(LogicalKeyboardKey.comma): state.openSettings,
      },
      child: Scaffold(
        body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Sidebar(state: state),
          Expanded(
            child: ColoredBox(
              color: p.background,
              child: Stack(children: [
                Positioned.fill(
                  child: AnimatedSwitcher(
                    duration: Motion.page,
                    switchInCurve: Motion.ease,
                    switchOutCurve: Curves.easeIn,
                    layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                          position: Tween(begin: const Offset(0, 0.012), end: Offset.zero).animate(animation), child: child),
                    ),
                    // A new key means a new view: it fades in and starts at the top.
                    child: KeyedSubtree(key: ValueKey((kind, state.selected, state.todayOnly)), child: page),
                  ),
                ),
                if (!state.showSettings) _Toolbar(state: state, count: items.length, search: _search, searchFocus: _searchFocus),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({required this.state, required this.count, required this.search, required this.searchFocus});

  final AppState state;
  final int count;
  final TextEditingController search;
  final FocusNode searchFocus;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final sel = state.selected;
    final title = sel == null
        ? 'Today in AI'
        : state.categories.firstWhere((c) => c.id == sel, orElse: () => NewsCategory(id: sel, name: sel)).name;
    final stories = '$count ${count == 1 ? 'story' : 'stories'}';
    final today = state.countWithin(const Duration(hours: 24), category: sel);
    final subtitle = state.feed == null
        ? (state.error == null || state.loading ? 'Loading…' : 'Not updated yet')
        : (state.query.trim().isNotEmpty || state.todayOnly ? stories : '$stories, $today new today');

    return SizedBox(
      height: toolbarHeight + 14,
      child: Stack(children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.76, 1],
                  colors: [p.background, p.background.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
        ),
        // Starts below the title bar strip, which belongs to window dragging.
        LayoutBuilder(
          builder: (context, box) => Padding(
            padding: EdgeInsets.fromLTRB(pageGutter(box.maxWidth), 32, pageGutter(box.maxWidth), 0),
            child: SizedBox(
              height: 36,
              child: Row(children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Type.title.copyWith(color: p.text, height: 1.2)),
                      Text(subtitle,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: Type.caption.copyWith(color: p.secondary, height: 1.2)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Segmented(
                  labels: const ['All', 'Today'],
                  index: state.todayOnly ? 1 : 0,
                  onChanged: (i) => state.setTodayOnly(i == 1),
                ),
                const SizedBox(width: 10),
                SearchBox(controller: search, focusNode: searchFocus, onChanged: state.setQuery, wide: box.maxWidth >= twoColumnWidth),
                const SizedBox(width: 10),
                GlassButton(
                  icon: CupertinoIcons.arrow_clockwise,
                  label: 'Refresh',
                  spinning: state.loading,
                  onTap: state.refresh,
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}
