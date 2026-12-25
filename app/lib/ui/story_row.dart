import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../models.dart';
import 'logo_avatar.dart';
import 'parts.dart';
import 'theme.dart';

String _spoken(NewsItem i) =>
    '${i.title}. ${i.source}${i.isPrimary ? ', official' : ''}, ${timeAgo(i.published)}${i.isPodcast ? '. Video' : ''}';

/// Compact story: source and time, headline, one line of summary. Opens the article.
class StoryRow extends StatelessWidget {
  const StoryRow({super.key, required this.item});

  /// Rows are inset by this much so their hover shape can extend past the text.
  static const inset = 12.0;

  final NewsItem item;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Pressable(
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
          if (item.summary.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(item.summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: Type.body.copyWith(color: p.secondary)),
          ],
        ]),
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
    return Pressable(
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
          if (item.summary.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(item.summary, maxLines: 5, overflow: TextOverflow.ellipsis, style: Type.lead.copyWith(color: p.secondary)),
          ],
        ]),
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
    return Pressable(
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
        ]),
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
