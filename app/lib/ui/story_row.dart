import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../ai/ai_summaries.dart';
import '../models.dart';
import 'logo_avatar.dart';
import 'parts.dart';
import 'theme.dart';

String _spoken(NewsItem i) =>
    '${i.title}. ${i.source}${i.isPrimary ? ', official' : ''}, ${timeAgo(i.published)}${i.isPodcast ? '. Video' : ''}';

/// A story whose summary can be opened in place. The story itself still opens the article;
/// "Show more" below it shows the whole summary, the details and a link to the article.
/// With the user's own AI key, opening a story also has their AI write a fuller summary.
class _Expandable extends StatefulWidget {
  const _Expandable({required this.item, required this.lines, required this.style, required this.builder, this.inset = 0});

  final NewsItem item;
  final int lines; // of the summary while closed
  final TextStyle style;
  final double inset; // side padding the story puts around its summary
  final Widget Function(Widget? summary) builder;

  @override
  State<_Expandable> createState() => _ExpandableState();
}

class _ExpandableState extends State<_Expandable> {
  bool _open = false;

  void _toggle(AiSummaries? ai) {
    setState(() => _open = !_open);
    if (_open) ai?.improve(widget.item);
  }

  bool _isCut(BuildContext context, String text, TextStyle style, double width) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      maxLines: widget.lines,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width);
    final cut = painter.didExceedMaxLines;
    painter.dispose();
    return cut;
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final ai = AiScope.maybeOf(context);
    final own = ai?.summaryOf(item); // written with the user's key
    final text = own?.summary ?? item.summary;
    final details = own?.details ?? item.details;
    final writing = ai?.isWriting(item) ?? false;
    final error = ai?.errorOf(item);
    final p = Palette.of(context);
    final style = widget.style.copyWith(color: p.secondary);
    return LayoutBuilder(builder: (context, box) {
      final summary = text.isEmpty
          ? null
          : Text(text,
              maxLines: _open ? null : widget.lines, overflow: _open ? null : TextOverflow.ellipsis, style: style);
      final story = widget.builder(summary);
      final more = _open ||
          details.isNotEmpty ||
          (ai?.canImprove(item) ?? false) ||
          (summary != null && _isCut(context, text, style, box.maxWidth - widget.inset * 2));
      if (!more) {
        return story;
      }
      final content = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        story,
        Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.inset),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Rows already have space under their summary.
            if (_open && widget.inset == 0) const SizedBox(height: 10),
            if (_open)
              for (final paragraph in details.split(RegExp(r'\n+')))
                if (paragraph.trim().isNotEmpty)
                  Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(paragraph.trim(), style: style)),
            if (_open && writing)
              _Notice(icon: CupertinoIcons.sparkles, text: 'Your AI is reading the article…', color: p.secondary)
            else if (_open && error != null)
              _Notice(icon: CupertinoIcons.exclamationmark_triangle, text: error, color: p.warning),
            Wrap(spacing: 16, children: [
              _TextButton(
                text: _open ? 'Show less' : 'Show more',
                label: '${_open ? 'Show less' : 'Show more'}: ${item.title}',
                icon: _open ? CupertinoIcons.chevron_up : CupertinoIcons.chevron_down,
                onTap: () => _toggle(ai),
              ),
              if (_open && !writing && error != null && ai != null)
                _TextButton(
                  text: 'Try again',
                  label: 'Try again: ${item.title}',
                  icon: CupertinoIcons.arrow_clockwise,
                  onTap: () => ai.improve(item),
                ),
              if (_open)
                _TextButton(
                  text: item.isPodcast ? 'Watch the video' : 'Read full article',
                  label: '${item.isPodcast ? 'Watch the video' : 'Read full article'}: ${item.title}',
                  icon: CupertinoIcons.arrow_up_right,
                  link: true,
                  onTap: () => openLink(item.url),
                ),
            ]),
            const SizedBox(height: 6),
          ]),
        ),
      ]);
      return Motion.reduced
          ? content
          : AnimatedSize(duration: Motion.page, curve: Motion.ease, alignment: Alignment.topLeft, child: content);
    });
  }
}

/// One line on what the user's AI is doing, or why it couldn't.
class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 14, color: color)),
            const SizedBox(width: 7),
            Expanded(child: Text(text, style: Type.caption.copyWith(color: Palette.of(context).secondary))),
          ]),
        ),
      );
}

/// Small text button with an icon after it.
class _TextButton extends StatelessWidget {
  const _TextButton({required this.text, required this.label, required this.icon, required this.onTap, this.link = false});

  final String text;
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool link;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Pressable(
      onTap: onTap,
      label: label,
      link: link,
      radius: 6,
      builder: (_, hover, pressed) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Opacity(
          opacity: pressed ? 0.6 : 1,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(text,
                style: Type.caption.copyWith(fontWeight: FontWeight.w600, color: hover ? p.text : p.secondary)),
            const SizedBox(width: 4),
            Icon(icon, size: 11, color: hover ? p.text : p.secondary),
          ]),
        ),
      ),
    );
  }
}

/// Compact story: source and time, headline, the start of the summary. Opens the article.
class StoryRow extends StatelessWidget {
  const StoryRow({super.key, required this.item});

  /// Rows are inset by this much so their hover shape can extend past the text.
  static const inset = 12.0;

  final NewsItem item;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return _Expandable(
      item: item,
      lines: 3,
      style: Type.body,
      inset: inset,
      builder: (summary) => Pressable(
        link: true,
        label: _spoken(item),
        onTap: () => openLink(item.url),
        radius: Corner.row,
        builder: (_, hover, pressed) => AnimatedContainer(
          duration: Motion.quick,
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(inset, 11, inset, 12),
          decoration: BoxDecoration(
            color: pressed ? p.fillStrong : (hover ? p.fill : p.fill.withValues(alpha: 0)),
            borderRadius: BorderRadius.circular(Corner.row),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            MetaLine(item: item, logo: true),
            const SizedBox(height: 6),
            Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Type.headline.copyWith(color: p.text)),
            if (summary != null) ...[
              const SizedBox(height: 3),
              summary,
            ],
          ]),
        ),
      ),
    );
  }
}

/// The front page's main story.
class LeadStory extends StatelessWidget {
  const LeadStory({super.key, required this.item, required this.titleSize, this.focusNode});

  final NewsItem item;
  final double titleSize;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final image = item.image ?? '';
    return _Expandable(
      item: item,
      lines: 5,
      style: Type.lead,
      builder: (summary) => Pressable(
        link: true,
        label: _spoken(item),
        onTap: () => openLink(item.url),
        focusNode: focusNode,
        radius: Corner.photo,
        builder: (_, hover, pressed) => AnimatedOpacity(
          duration: Motion.quick,
          opacity: pressed ? 0.7 : 1,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (image.isNotEmpty) ...[
              StoryPhoto(url: image, zoom: hover, video: item.isPodcast, pixels: 1600),
              const SizedBox(height: 16),
            ],
            MetaLine(item: item, logo: image.isEmpty),
            const SizedBox(height: 8),
            Text(item.title,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: titleSize,
                    height: 1.14,
                    letterSpacing: -titleSize * 0.02,
                    fontWeight: FontWeight.w700,
                    color: p.text)),
            if (summary != null) ...[
              const SizedBox(height: 8),
              summary,
            ],
          ]),
        ),
      ),
    );
  }
}

/// Picture card for podcasts.
class StoryCard extends StatelessWidget {
  const StoryCard({super.key, required this.item});

  final NewsItem item;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return _Expandable(
      item: item,
      lines: 2,
      style: Type.body,
      builder: (summary) => Pressable(
        link: true,
        label: _spoken(item),
        onTap: () => openLink(item.url),
        radius: Corner.row,
        builder: (_, hover, pressed) => AnimatedOpacity(
          duration: Motion.quick,
          opacity: pressed ? 0.7 : 1,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            StoryPhoto(url: item.image ?? '', zoom: hover, video: item.isPodcast, radius: Corner.row, pixels: 640),
            const SizedBox(height: 10),
            MetaLine(item: item),
            const SizedBox(height: 4),
            Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Type.headline.copyWith(color: p.text)),
            if (summary != null) ...[const SizedBox(height: 3), summary],
          ]),
        ),
      ),
    );
  }
}

/// 16:9 photo that eases in as it loads and drifts closer on hover.
class StoryPhoto extends StatelessWidget {
  const StoryPhoto({
    super.key,
    required this.url,
    required this.zoom,
    required this.pixels,
    this.video = false,
    this.radius = Corner.photo,
  });

  final String url;
  final bool zoom;
  final int pixels; // decode width, so large originals don't fill memory
  final bool video;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final missing = Center(child: Icon(CupertinoIcons.photo, size: 24, color: p.tertiary));
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: p.raised, borderRadius: BorderRadius.circular(radius)),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: p.glassEdge, width: 0.5),
        ),
        child: Stack(fit: StackFit.expand, children: [
          if (url.isEmpty)
            missing
          else
            AnimatedScale(
              scale: zoom && !Motion.reduced ? 1.025 : 1,
              duration: Motion.reduced ? Duration.zero : const Duration(milliseconds: 700),
              curve: Motion.ease,
              child: Image.network(
                url,
                fit: BoxFit.cover,
                cacheWidth: pixels,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
                frameBuilder: (_, child, frame, sync) => sync
                    ? child
                    : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: Motion.page, curve: Motion.ease, child: child),
                errorBuilder: (_, _, _) => missing,
              ),
            ),
          if (video)
            Positioned(
              right: 10,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
                decoration: BoxDecoration(color: const Color(0xA6000000), borderRadius: BorderRadius.circular(12)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(CupertinoIcons.play_fill, size: 10, color: Colors.white),
                  const SizedBox(width: 5),
                  Text('Video', style: Type.caption.copyWith(fontWeight: FontWeight.w600, color: Colors.white)),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Source, official seal, other coverage and age, on one line.
class MetaLine extends StatelessWidget {
  const MetaLine({super.key, required this.item, this.logo = false});

  final NewsItem item;
  final bool logo; // with the logo, the time sits at the far edge

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final style = Type.caption.copyWith(color: p.secondary);
    final more = item.alsoCoveredBy.length;
    final source = [
      if (logo) ...[LogoAvatar(item: item), const SizedBox(width: 6)],
      Flexible(
        child: Text(item.source,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: style.copyWith(fontWeight: FontWeight.w600)),
      ),
      if (item.isPrimary) ...[
        const SizedBox(width: 4),
        Tooltip(
          message: 'Official: published by the company itself',
          child: Icon(CupertinoIcons.checkmark_seal, size: 13, color: p.text),
        ),
      ],
      if (more > 0) ...[
        const SizedBox(width: 6),
        Tooltip(
          message: 'Also covered by ${item.alsoCoveredBy.map((c) => c.source).join(', ')}',
          child: Text('+$more ${more == 1 ? 'source' : 'sources'}', style: style),
        ),
      ],
    ];
    return Row(children: [
      if (logo) Expanded(child: Row(children: source)) else ...source,
      const SizedBox(width: 6),
      Text(timeAgo(item.published), style: style),
    ]);
  }
}
