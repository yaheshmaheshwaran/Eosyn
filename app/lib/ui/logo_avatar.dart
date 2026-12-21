import 'package:flutter/material.dart';

import 'theme.dart';

/// Small rounded logo at the start of each headline. Shows the company logo
/// (or the video thumbnail for podcasts); falls back to a coloured letter.
class LogoAvatar extends StatelessWidget {
  const LogoAvatar({super.key, required this.url, required this.name, required this.color, this.size = 36});

  final String? url;
  final String name;
  final Color color;
  final double size;

  bool get _isPhoto => url != null && (url!.contains('ytimg.com') || url!.contains('youtube.com'));

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final letter = _Letter(name: name, color: color, size: size);
    final radius = BorderRadius.circular(size * 0.24);
    if (url == null || url!.isEmpty) return letter;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: _isPhoto ? Colors.black : p.window,
        borderRadius: radius,
        border: Border.all(color: p.hairline, width: 0.5),
      ),
      clipBehavior: Clip.antiAlias,
      padding: EdgeInsets.all(_isPhoto ? 0 : size * 0.16),
      child: Image.network(
        url!,
        fit: _isPhoto ? BoxFit.cover : BoxFit.contain,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        frameBuilder: (context, child, frame, sync) => frame == null && !sync ? Center(child: letter) : child,
        errorBuilder: (_, _, _) => Center(child: letter),
      ),
    );
  }
}

class _Letter extends StatelessWidget {
  const _Letter({required this.name, required this.color, required this.size});

  final String name;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final letter = trimmed.isEmpty ? '•' : trimmed.characters.first.toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(size * 0.24),
      ),
      child: Text(letter, style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.w600, color: color)),
    );
  }
}
