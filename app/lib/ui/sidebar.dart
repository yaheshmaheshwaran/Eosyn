import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../app_state.dart';
import 'parts.dart';
import 'theme.dart';

/// "All news", the five categories with on/off switches, and the update status.
/// On the Mac it is see-through: the window puts system glass behind it.
class Sidebar extends StatelessWidget {
  const Sidebar({super.key, required this.state});

  /// Keep in step with `sidebarWidth` in MainFlutterWindow.swift.
  static const width = 248.0;

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: hasNativeGlass ? null : p.sidebar,
        border: Border(right: BorderSide(color: p.line, width: 0.5)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const _Brand(),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
            children: [
              _Row(
                icon: CupertinoIcons.square_list,
                label: 'All news',
                count: state.feed == null ? null : state.allCount,
                selected: state.selected == null && !state.showSettings,
                onTap: () => state.select(null),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 18, 10, 6),
                child: Text('Categories', style: Type.caption.copyWith(fontWeight: FontWeight.w600, color: p.secondary)),
              ),
              for (final c in state.categories)
                _Row(
                  icon: categoryIcon(c.id),
                  label: c.name,
                  count: state.feed == null ? null : state.countFor(c.id),
                  selected: state.selected == c.id && !state.showSettings,
                  enabled: state.enabled.contains(c.id),
                  onTap: () => state.select(c.id),
                  onToggle: () => state.toggle(c.id),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
          child: _Row(
            icon: CupertinoIcons.gear,
            label: 'Settings',
            count: null,
            selected: state.showSettings,
            onTap: state.openSettings,
          ),
        ),
        _Status(state: state),
      ]),
    );
  }
}

/// The logo and name, under the window buttons.
class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 48, 18, 14),
      child: Row(children: [
        Image.asset('assets/eosyn_icon.png',
            width: 28, height: 28, filterQuality: FilterQuality.medium, excludeFromSemantics: true),
        const SizedBox(width: 9),
        Text('Eosyn', style: Type.title.copyWith(color: Palette.of(context).text)),
      ]),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.enabled = true,
    this.onToggle,
  });

  final IconData icon;
  final String label;
  final int? count; // unknown until the first download
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final color = enabled ? p.text : p.secondary;
    final toggle = onToggle;
    return SizedBox(
      height: 34,
      child: Stack(children: [
        Positioned.fill(
          child: Pressable(
            onTap: onTap,
            label: count == null ? label : '$label, $count stories',
            selected: selected,
            builder: (_, hover, pressed) => AnimatedContainer(
              duration: Motion.quick,
              padding: EdgeInsets.only(left: 10, right: toggle == null ? 11 : 47),
              decoration: BoxDecoration(
                color: selected || pressed ? p.fillStrong : (hover ? p.fill : p.fill.withValues(alpha: 0)),
                borderRadius: BorderRadius.circular(Corner.item),
              ),
              child: Row(children: [
                Icon(icon, size: 17, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Type.body.copyWith(fontWeight: selected ? FontWeight.w600 : FontWeight.w400, color: color)),
                ),
                const SizedBox(width: 4),
                Text(count == null ? '' : '$count',
                    style: Type.caption.copyWith(color: p.secondary, fontFeatures: const [FontFeature.tabularFigures()])),
              ]),
            ),
          ),
        ),
        if (toggle != null)
          Align(
            alignment: Alignment.centerRight,
            child: Tooltip(
              message: enabled ? 'Hide from All news' : 'Show in All news',
              excludeFromSemantics: true,
              child: MiniSwitch(value: enabled, label: 'Show $label in All news', onChanged: toggle),
            ),
          ),
      ]),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final feed = state.feed;
    final failed = state.error != null && !state.loading;
    final title = state.loading ? 'Updating…' : (failed ? 'Couldn’t update' : 'Up to date');
    final detail = failed ? state.error! : (feed == null ? 'Getting the latest news' : 'Updated ${timeAgo(feed.generatedAt)}');
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 16, 18),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Spin(
          on: state.loading,
          child: Icon(
            state.loading
                ? CupertinoIcons.arrow_clockwise
                : (failed ? CupertinoIcons.exclamationmark_triangle : CupertinoIcons.checkmark_circle),
            size: 16,
            color: state.loading ? p.secondary : (failed ? p.warning : p.success),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Type.caption.copyWith(fontWeight: FontWeight.w600, color: p.text)),
            Text(detail, maxLines: 4, overflow: TextOverflow.ellipsis, style: Type.caption.copyWith(color: p.secondary)),
            if (failed)
              Pressable(
                onTap: state.refresh,
                label: 'Try again',
                radius: 4,
                builder: (_, hover, _) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text('Try again',
                      style: Type.caption.copyWith(
                          fontWeight: FontWeight.w600,
                          color: p.text,
                          decoration: hover ? TextDecoration.underline : null)),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}
