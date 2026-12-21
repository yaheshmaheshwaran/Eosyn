import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import 'theme.dart';

/// Left sidebar: "All news" plus the five categories, each with an on/off switch.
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
        const SizedBox(height: 52), // room for the window buttons in the transparent title bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(7)),
              child: const Text('E', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
            ),
            const SizedBox(width: 10),
            Text('Eosyn', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.text, letterSpacing: -0.2)),
          ]),
        ),
        const SizedBox(height: 22),
        _SidebarRow(
          icon: Icons.newspaper_rounded,
          color: p.accent,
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
            color: CategoryStyle.of(c.id).color,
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
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(state.error!, style: const TextStyle(fontSize: 11, color: Color(0xFFFF9F0A), height: 1.4)),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 10, 14),
          child: Row(children: [
            Expanded(
              child: Text(
                feed == null ? 'Not updated yet' : 'Updated ${timeAgo(feed.generatedAt)}',
                style: TextStyle(fontSize: 11.5, color: p.secondary),
              ),
            ),
            _RefreshButton(state: state),
          ]),
        ),
      ]),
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
              height: 34,
              padding: const EdgeInsets.only(left: 10, right: 4),
              decoration: BoxDecoration(
                color: widget.selected ? p.selected : (_hover ? p.hover : Colors.transparent),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Row(children: [
                Icon(widget.icon, size: 17, color: dim ? p.tertiary : widget.color),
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

class _RefreshButton extends StatelessWidget {
  const _RefreshButton({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    if (state.loading) {
      return const SizedBox(
        width: 32,
        height: 32,
        child: Center(child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.6))),
      );
    }
    return IconButton(
      tooltip: 'Refresh now',
      iconSize: 17,
      visualDensity: VisualDensity.compact,
      onPressed: state.refresh,
      icon: Icon(Icons.refresh_rounded, color: p.secondary),
    );
  }
}
