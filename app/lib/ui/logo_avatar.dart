import 'package:flutter/material.dart';

import '../models.dart';
import 'theme.dart';

/// Small rounded company logo beside the source name; falls back to a letter.
/// Podcasts carry a video thumbnail instead of a logo, so they use the letter.
class LogoAvatar extends StatelessWidget {
  const LogoAvatar({super.key, required this.item, this.size = 18});

  final NewsItem item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final url = item.logo ?? '';
    final name = item.logoName.trim();
    final letter = Center(
      child: Text(name.isEmpty ? '•' : name.characters.first.toUpperCase(),
          style: TextStyle(fontSize: size * 0.5, height: 1, fontWeight: FontWeight.w700, color: const Color(0xFF4A4A50))),
    );
    final isThumbnail = url.contains('ytimg.com') || url.contains('youtube.com');
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(size * 0.27)),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.27),
        border: Border.all(color: p.glassEdge, width: 0.5),
      ),
      child: url.isEmpty || isThumbnail
          ? letter
          : Image.network(
              url,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
              frameBuilder: (_, child, frame, sync) => frame == null && !sync ? letter : child,
              errorBuilder: (_, _, _) => letter,
            ),
    );
  }
}
