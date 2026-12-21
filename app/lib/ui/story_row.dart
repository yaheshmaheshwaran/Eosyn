import 'package:flutter/material.dart';

import '../models.dart';
import 'logo_avatar.dart';
import 'parts.dart';
import 'theme.dart';

/// One story: logo, category tags, headline, source line, summary paragraph and the open button.
class StoryRow extends StatefulWidget {
  const StoryRow({super.key, required this.item, required this.showCategories});

  final NewsItem item;
  final Set<String> showCategories;

  @override
  State<StoryRow> createState() => _StoryRowState();
}

class _StoryRowState extends State<StoryRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final item = widget.item;
    final tags = item.categories.where(widget.showCategories.contains).take(3).toList();
    final firstColor = CategoryStyle.of(item.categories.isEmpty ? '' : item.categories.first).color(context);
    final isNew = DateTime.now().toUtc().difference(item.published).inHours < 6;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openLink(item.url),
        child: Semantics(
          link: true,
          label: item.title,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
            decoration: BoxDecoration(
              color: _hover ? p.hover : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              LogoAvatar(url: item.logo, name: item.logoName, color: firstColor, size: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (tags.isNotEmpty || isNew)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Wrap(spacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        for (final t in tags)
                          Text(shortCategoryNames[t] ?? t,
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: CategoryStyle.of(t).color(context))),
                        if (isNew)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(5)),
                            child: Text('New', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: p.accent)),
                          ),
                      ]),
                    ),
                  Text(item.title,
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, height: 1.3, color: p.text, letterSpacing: -0.15)),
                  const SizedBox(height: 3),
                  _MetaLine(item: item),
                  if (item.summary.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(item.summary,
                        maxLines: 6,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13.5, height: 1.55, color: p.text.withValues(alpha: 0.80))),
                  ],
                ]),
              ),
              const SizedBox(width: 14),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: AnimatedOpacity(
                  opacity: _hover ? 1 : 0.55,
                  duration: const Duration(milliseconds: 140),
                  child: OrbButton(onTap: () => openLink(item.url), tooltip: item.isPodcast ? 'Watch episode' : 'Read story', size: 34),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.item});

  final NewsItem item;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final style = TextStyle(fontSize: 12, color: p.secondary);
    final more = item.alsoCoveredBy.length;
    return Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
      Text(item.source, style: style.copyWith(fontWeight: FontWeight.w600)),
      Text('·', style: style),
      Text(timeAgo(item.published), style: style),
      if (item.isPrimary) ...[
        Text('·', style: style),
        Tooltip(
          message: 'Published by the company itself',
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.verified_rounded, size: 13, color: p.accent),
            const SizedBox(width: 3),
            Text('Official', style: style.copyWith(color: p.accent, fontWeight: FontWeight.w600)),
          ]),
        ),
      ],
      if (more > 0) ...[
        Text('·', style: style),
        Tooltip(
          message: 'Also covered by ${item.alsoCoveredBy.map((c) => c.source).join(', ')}',
          child: Text('+$more ${more == 1 ? 'source' : 'sources'}', style: style),
        ),
      ],
    ]);
  }
}
