import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import 'parts.dart';
import 'story_row.dart';
import 'theme.dart';

/// Space the floating toolbar covers at the top of the page.
const toolbarHeight = 78.0;

/// From this width the page uses two columns.
const twoColumnWidth = 720.0;

/// Side margin for the page and the toolbar, so their edges line up. Very wide windows centre the content.
double pageGutter(double width) => math.max(width >= twoColumnWidth ? 32 : 22, (width - 1200) / 2);

/// How stories are shared out between the parts of the front page.
@visibleForTesting
class FrontPageStories {
  FrontPageStories(List<NewsItem> items) : assert(items.isNotEmpty) {
    bool hasPhoto(NewsItem i) => (i.image ?? '').isNotEmpty;
    lead = items.where((i) => hasPhoto(i) && !i.isPodcast).firstOrNull ?? items.where(hasPhoto).firstOrNull ?? items.first;
    final rest = items.where((i) => !identical(i, lead)).toList();
    final news = rest.where((i) => !i.isPodcast).toList();
    beside = (news.length > 4 ? news : rest).take(5).toList();
    final left = rest.where((i) => !beside.contains(i));
    podcasts = left.where((i) => i.isPodcast).toList();
    more = left.where((i) => !i.isPodcast).toList();
  }

  late final NewsItem lead; // the best story with a photo
  late final List<NewsItem> beside;
  late final List<NewsItem> podcasts;
  late final List<NewsItem> more;
}

/// The front page: a lead story, five more beside it, a podcast shelf, then the rest.
class FrontPage extends StatefulWidget {
  const FrontPage({super.key, required this.items, required this.onlyPodcasts});

  final List<NewsItem> items;
  final bool onlyPodcasts;

  @override
  State<FrontPage> createState() => _FrontPageState();
}

class _FrontPageState extends State<FrontPage> {
  final _leadFocus = FocusNode();

  // Keeps the story you move to clear of the toolbar.
  final _order = ReadingOrderTraversalPolicy(requestFocusCallback: (node, {alignmentPolicy, alignment, duration, curve}) {
    node.requestFocus();
    final context = node.context;
    if (context != null) Scrollable.ensureVisible(context, alignment: 0.4, duration: Motion.page, curve: Motion.ease);
  });

  @override
  void dispose() {
    _leadFocus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    // The first arrow press goes to the lead story; after that arrows move between stories.
    if (node.hasPrimaryFocus && event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _leadFocus.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final s = FrontPageStories(widget.items);
    return FocusTraversalGroup(
      policy: _order,
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= twoColumnWidth;
          final gutter = pageGutter(box.maxWidth);
          final width = box.maxWidth - gutter * 2;
          final lead = LeadStory(
              key: ValueKey(s.lead.id), item: s.lead, focusNode: _leadFocus, titleSize: (box.maxWidth * 0.03).clamp(22, 32).toDouble());
          final beside = _Rows(items: s.beside);
          return SingleChildScrollView(
            padding: const EdgeInsets.only(top: toolbarHeight + 8, bottom: 32),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (wide)
                Padding(
                  padding: EdgeInsets.only(left: gutter, right: gutter - StoryRow.inset),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 165, child: lead),
                    const SizedBox(width: 20),
                    Expanded(flex: 110, child: Transform.translate(offset: const Offset(0, -11), child: beside)),
                  ]),
                )
              else ...[
                Padding(padding: EdgeInsets.symmetric(horizontal: gutter), child: lead),
                const SizedBox(height: 12),
                Padding(padding: EdgeInsets.symmetric(horizontal: gutter - StoryRow.inset), child: beside),
              ],
              if (s.podcasts.isNotEmpty) ...[
                const SizedBox(height: 32),
                if (widget.onlyPodcasts)
                  _CardGrid(items: s.podcasts, gutter: gutter, width: width)
                else
                  _Shelf(items: s.podcasts, gutter: gutter, cardWidth: (width * 0.29).clamp(200, 280).toDouble()),
              ],
              if (s.more.isNotEmpty) ...[
                const SizedBox(height: 32),
                Padding(padding: EdgeInsets.symmetric(horizontal: gutter), child: const _Heading('More stories')),
                const SizedBox(height: 4),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: gutter - StoryRow.inset),
                  child: _Rows(items: s.more, columns: wide ? 2 : 1),
                ),
              ],
            ]),
          );
        }),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
      header: true, child: Text(text, style: Type.section.copyWith(color: Palette.of(context).text)));
}

/// Story rows with hairlines between them, in one or two columns.
class _Rows extends StatelessWidget {
  const _Rows({required this.items, this.columns = 1});

  final List<NewsItem> items;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(children: [
      for (var i = 0; i < items.length; i += columns) ...[
        if (i > 0)
          Row(children: [
            for (var c = 0; c < columns; c++)
              Expanded(
                child: Container(
                    height: 0.5, margin: const EdgeInsets.symmetric(horizontal: StoryRow.inset, vertical: 1), color: p.line),
              ),
          ]),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var c = 0; c < columns; c++)
            Expanded(child: i + c < items.length ? StoryRow(key: ValueKey(items[i + c].id), item: items[i + c]) : const SizedBox()),
        ]),
      ],
    ]);
  }
}

class _CardGrid extends StatelessWidget {
  const _CardGrid({required this.items, required this.gutter, required this.width});

  final List<NewsItem> items;
  final double gutter;
  final double width;

  @override
  Widget build(BuildContext context) {
    const gap = 20.0;
    final columns = (width / 250).floor().clamp(2, 4);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: gutter),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const _Heading('More episodes'),
        const SizedBox(height: 14),
        Wrap(spacing: gap, runSpacing: 26, children: [
          for (final i in items)
            SizedBox(width: ((width - gap * (columns - 1)) / columns).floorToDouble(), child: StoryCard(key: ValueKey(i.id), item: i)),
        ]),
      ]),
    );
  }
}

/// A sideways shelf of podcasts, with arrows for people using a mouse.
class _Shelf extends StatefulWidget {
  const _Shelf({required this.items, required this.gutter, required this.cardWidth});

  final List<NewsItem> items;
  final double gutter;
  final double cardWidth;

  @override
  State<_Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<_Shelf> {
  static const _gap = 18.0;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _page(int direction) {
    final position = _scroll.position;
    final step = widget.cardWidth + _gap;
    final cards = math.max(1, (position.viewportDimension / step).floor() - 1);
    final target = (((position.pixels / step).round() + direction * cards) * step).clamp(0.0, position.maxScrollExtent);
    Motion.reduced
        ? _scroll.jumpTo(target)
        : _scroll.animateTo(target, duration: const Duration(milliseconds: 450), curve: Motion.ease);
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: EdgeInsets.symmetric(horizontal: widget.gutter),
        child: Row(children: [
          const Expanded(child: _Heading('Watch and listen')),
          _ShelfArrow(icon: CupertinoIcons.chevron_left, label: 'Previous podcasts', onTap: () => _page(-1)),
          const SizedBox(width: 2),
          _ShelfArrow(icon: CupertinoIcons.chevron_right, label: 'More podcasts', onTap: () => _page(1)),
        ]),
      ),
      const SizedBox(height: 8),
      SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: widget.gutter, vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (n, i) in widget.items.indexed)
            Padding(
              padding: EdgeInsets.only(left: n == 0 ? 0 : _gap),
              child: SizedBox(width: widget.cardWidth, child: StoryCard(key: ValueKey(i.id), item: i)),
            ),
        ]),
      ),
    ]);
  }
}

class _ShelfArrow extends StatelessWidget {
  const _ShelfArrow({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Pressable(
      onTap: onTap,
      label: label,
      radius: 14,
      builder: (_, hover, pressed) => AnimatedContainer(
        duration: Motion.quick,
        width: 28,
        height: 28,
        decoration: BoxDecoration(
            shape: BoxShape.circle, color: pressed ? p.fillStrong : (hover ? p.fill : p.fill.withValues(alpha: 0))),
        child: Icon(icon, size: 14, color: p.secondary),
      ),
    );
  }
}
