import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import 'theme.dart';

/// Left sidebar: the Eosyn mark, "All news", and the five categories with on/off switches.
class Sidebar extends StatelessWidget {
  const Sidebar({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final feed = state.feed;

    return Container(
      width: 268,
      decoration: BoxDecoration(
        color: p.sidebar,
        border: Border(right: BorderSide(color: p.hairline, width: 0.5)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 50), // room for the window buttons in the transparent title bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Image.asset('assets/eosyn_icon.png', width: 30, height: 30, filterQuality: FilterQuality.medium),
            ),
            const SizedBox(width: 10),
            Text('Eosyn', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.text, letterSpacing: -0.4)),
          ]),
        ),
        const SizedBox(height: 22),
        _SidebarRow(
          icon: Icons.view_agenda_rounded,
          color: p.text,
          label: 'All news',
          count: state.allCount,
          selected: state.selected == null,
          onTap: () => state.select(null),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: Text('Categories', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: p.secondary)),
        ),
        for (final c in state.categories)
          _SidebarRow(
            icon: CategoryStyle.of(c.id).icon,
            color: CategoryStyle.of(c.id).color(context),
            label: c.name,
            count: state.countFor(c.id),
            selected: state.selected == c.id,
            enabled: state.enabled.contains(c.id),
            onTap: () => state.select(c.id),
            onToggle: () => state.toggle(c.id),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Text('Switch a category off to hide it from All news.',
              style: TextStyle(fontSize: 11, color: p.tertiary, height: 1.4)),
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: BoxDecoration(
              color: p.card.withValues(alpha: p.isDark ? 0.6 : 0.7),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.hairline, width: 0.5),
            ),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(state.loading ? 'Updating…' : (state.error != null ? 'Showing saved news' : 'Up to date'),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.text)),
                  const SizedBox(height: 1),
                  Text(
                    state.error ?? (feed == null ? 'Not updated yet' : 'Updated ${timeAgo(feed.generatedAt)}'),
                    maxLines: 3,
                    style: TextStyle(fontSize: 11.5, color: p.secondary, height: 1.35),
                  ),
                ]),
              ),
              if (state.loading)
                const SizedBox(
                    width: 32, height: 32, child: Center(child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.6))))
              else
                _RefreshOrb(onTap: state.refresh),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _RefreshOrb extends StatelessWidget {
  const _RefreshOrb({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Tooltip(
      message: 'Refresh now',
      child: IconButton(
        onPressed: onTap,
        iconSize: 17,
        visualDensity: VisualDensity.compact,
        icon: Icon(Icons.refresh_rounded, color: p.secondary),
      ),
    );
  }
}

class _SidebarRow extends StatefulWidget {
  const _SidebarRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.enabled = true,
    this.onToggle,
  });

  final IconData icon;
  final Color color;
  final String label;
  final int count;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback? onToggle;

  @override
  State<_SidebarRow> createState() => _SidebarRowState();
}

class _SidebarRowState extends State<_SidebarRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final dim = !widget.enabled;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Semantics(
            button: true,
            selected: widget.selected,
            label: '${widget.label}, ${widget.count} stories',
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              height: 36,
              padding: const EdgeInsets.only(left: 8, right: 4),
              decoration: BoxDecoration(
                color: widget.selected ? p.card : (_hover ? p.hover : Colors.transparent),
                borderRadius: BorderRadius.circular(9),
                boxShadow: widget.selected
                    ? [BoxShadow(color: Colors.black.withValues(alpha: p.isDark ? 0.3 : 0.06), blurRadius: 4, offset: const Offset(0, 1))]
                    : null,
              ),
              child: Row(children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: dim ? p.tertiary.withValues(alpha: 0.35) : widget.color,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Icon(widget.icon, size: 14, color: p.isDark && widget.color == p.text ? p.window : Colors.white),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(widget.label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w500,
                          color: dim ? p.secondary : p.text)),
                ),
                Text('${widget.count}', style: TextStyle(fontSize: 12, color: p.tertiary)),
                if (widget.onToggle != null)
                  Transform.scale(
                    scale: 0.62,
                    child: CupertinoSwitch(
                      value: widget.enabled,
                      activeTrackColor: widget.color,
                      onChanged: (_) => widget.onToggle!(),
                    ),
                  )
                else
                  const SizedBox(width: 10),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
