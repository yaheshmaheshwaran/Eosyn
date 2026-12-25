import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../app_state.dart';
import 'front_page.dart';
import 'parts.dart';
import 'theme.dart';

/// Shown when there are no stories: says why, and offers the one action that helps.
class EmptyPage extends StatelessWidget {
  const EmptyPage({super.key, required this.state, required this.onClearSearch});

  final AppState state;
  final VoidCallback onClearSearch;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final query = state.query.trim();
    final (IconData icon, String title, String body, String action, VoidCallback onTap) = switch (state) {
      _ when state.feed == null => (
          CupertinoIcons.wifi_slash,
          'Can’t load the news',
          state.error ?? 'Check your internet connection.',
          'Try again',
          state.refresh,
        ),
      _ when query.isNotEmpty => (
          CupertinoIcons.search,
          'No results for “$query”',
          'Try a company, a person or a publication.',
          'Clear search',
          onClearSearch,
        ),
      _ when state.selected == null && state.enabled.isEmpty => (
          CupertinoIcons.eye_slash,
          'All categories are off',
          'Turn one on in the sidebar to see its stories.',
          'Turn all on',
          () => [for (final c in state.categories) c.id].forEach(state.toggle),
        ),
      _ when state.todayOnly => (
          CupertinoIcons.clock,
          'Nothing new in the last 24 hours',
          'Stories from the past few days are still here.',
          'Show all stories',
          () => state.setTodayOnly(false),
        ),
      _ => (
          CupertinoIcons.tray,
          'Nothing here right now',
          'New stories arrive every few hours.',
          'Check for news',
          state.refresh,
        ),
    };
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, toolbarHeight, 24, 40),
        child: Column(children: [
          Icon(icon, size: 36, color: p.tertiary),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: Type.title.copyWith(color: p.text)),
          const SizedBox(height: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Text(body, textAlign: TextAlign.center, style: Type.body.copyWith(color: p.secondary)),
          ),
          const SizedBox(height: 18),
          MainButton(label: action, onTap: onTap),
        ]),
      ),
    );
  }
}

/// First launch: the page's shape while the first download runs.
class LoadingPage extends StatefulWidget {
  const LoadingPage({super.key});

  @override
  State<LoadingPage> createState() => _LoadingPageState();
}

class _LoadingPageState extends State<LoadingPage> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void initState() {
    super.initState();
    if (!Motion.reduced) _pulse.repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget bar(double widthFactor, double height) => Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: widthFactor,
            child: Container(
                height: height, decoration: BoxDecoration(color: p.fillStrong, borderRadius: BorderRadius.circular(6))),
          ),
        );
    return Semantics(
      label: 'Loading the latest AI news',
      child: FadeTransition(
        opacity: Tween(begin: 1.0, end: 0.45).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(32, toolbarHeight + 8, 32, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              flex: 165,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: DecoratedBox(
                      decoration: BoxDecoration(color: p.fillStrong, borderRadius: BorderRadius.circular(Corner.photo))),
                ),
                const SizedBox(height: 20),
                bar(0.25, 12),
                bar(0.95, 24),
                bar(0.7, 24),
                bar(1, 13),
                bar(0.85, 13),
              ]),
            ),
            const SizedBox(width: 32),
            Expanded(
              flex: 110,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var i = 0; i < 5; i++) ...[bar(0.4, 11), bar(0.95, 14), bar(0.7, 14), const SizedBox(height: 22)],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
