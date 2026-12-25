import 'dart:ui';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import 'accessibility.dart';
import 'theme.dart';

/// Base for everything clickable: hover, pressed and keyboard-focus states,
/// Return/Space to activate, and one label for VoiceOver.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onTap,
    required this.label,
    required this.builder,
    this.radius = Corner.item,
    this.link = false,
    this.selected,
    this.toggled,
    this.focusNode,
  });

  final VoidCallback onTap;
  final String label;
  final Widget Function(BuildContext context, bool hover, bool pressed) builder;
  final double radius; // of the focus ring
  final bool link;
  final bool? selected;
  final bool? toggled;
  final FocusNode? focusNode;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _hover = false;
  bool _pressed = false;
  bool _focus = false;

  Object? _activate(Intent _) {
    widget.onTap();
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      button: !widget.link && widget.toggled == null,
      link: widget.link,
      selected: widget.selected,
      toggled: widget.toggled,
      label: widget.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: FocusableActionDetector(
        focusNode: widget.focusNode,
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: _activate),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(onInvoke: _activate),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              border: _focus
                  ? Border.all(color: p.accent.withValues(alpha: 0.55), width: 2.5, strokeAlign: BorderSide.strokeAlignOutside)
                  : null,
            ),
            child: widget.builder(context, _hover, _pressed),
          ),
        ),
      ),
    );
  }
}

/// Frosted glass for controls that float over scrolling stories. Solid with Reduce Transparency.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.highlight = false, this.focused = false});

  final Widget child;
  final bool highlight;
  final bool focused;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final radius = BorderRadius.circular(17);
    final solid = displaySettings.value.reduceTransparency;
    Widget surface = AnimatedContainer(
      duration: Motion.quick,
      decoration: BoxDecoration(
        color: Color.alphaBlend(highlight ? p.fill : Colors.transparent, solid ? p.raised : p.glass),
        borderRadius: radius,
        border: Border.all(
          color: focused ? p.accent.withValues(alpha: 0.55) : p.glassEdge,
          width: focused ? 2 : 0.5,
        ),
      ),
      child: child,
    );
    if (!solid) {
      surface = BackdropFilter(filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18), child: surface);
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.25 : 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
            blurStyle: BlurStyle.outer,
          ),
        ],
      ),
      child: ClipRRect(borderRadius: radius, child: surface),
    );
  }
}

/// Round glass button with one icon.
class GlassButton extends StatelessWidget {
  const GlassButton({super.key, required this.icon, required this.label, required this.onTap, this.spinning = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool spinning;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Pressable(
        onTap: onTap,
        label: label,
        radius: 17,
        builder: (_, hover, pressed) => AnimatedScale(
          scale: pressed ? 0.93 : 1,
          duration: Motion.move,
          curve: Motion.spring,
          child: Glass(
            highlight: hover,
            child: SizedBox.square(dimension: 34, child: Center(child: Spin(on: spinning, child: Icon(icon, size: 16, color: p.text)))),
          ),
        ),
      ),
    );
  }
}

/// Turns its child while [on]; with Reduce Motion it stays still.
class Spin extends StatefulWidget {
  const Spin({super.key, required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  State<Spin> createState() => _SpinState();
}

class _SpinState extends State<Spin> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  void _sync() {
    if (widget.on && !Motion.reduced) {
      if (!_turn.isAnimating) _turn.repeat();
    } else if (_turn.isAnimating) {
      _turn.animateTo(1, curve: Curves.easeOut).then((_) => _turn.value = 0, onError: (_) {});
    }
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(Spin old) {
    super.didUpdateWidget(old);
    if (old.on != widget.on) _sync();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(turns: _turn, child: widget.child);
}

/// Glass segmented control with a sliding thumb.
class Segmented extends StatelessWidget {
  const Segmented({super.key, required this.labels, required this.index, required this.onChanged});

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    const segment = 66.0;
    return Glass(
      child: SizedBox(
        width: segment * labels.length + 6,
        height: 34,
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Stack(children: [
            AnimatedAlign(
              alignment: Alignment(-1 + 2 * index / (labels.length - 1), 0),
              duration: Motion.move,
              curve: Motion.spring,
              child: FractionallySizedBox(
                widthFactor: 1 / labels.length,
                heightFactor: 1,
                child: DecoratedBox(decoration: BoxDecoration(color: p.fillStrong, borderRadius: BorderRadius.circular(14))),
              ),
            ),
            Row(children: [
              for (final (i, label) in labels.indexed)
                Expanded(
                  child: Pressable(
                    onTap: () => onChanged(i),
                    label: label,
                    selected: i == index,
                    radius: 14,
                    builder: (_, _, _) => Center(
                      child: Text(label,
                          maxLines: 1,
                          style: Type.body.copyWith(
                              fontWeight: i == index ? FontWeight.w600 : FontWeight.w500,
                              color: i == index ? p.text : p.secondary)),
                    ),
                  ),
                ),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Glass search field that widens while in use. Escape clears it, then leaves it.
class SearchBox extends StatefulWidget {
  const SearchBox({super.key, required this.controller, required this.focusNode, required this.onChanged, this.wide = true});

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final bool wide;

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  late final _changes = Listenable.merge([widget.controller, widget.focusNode]);

  void _clear() {
    widget.controller.clear();
    widget.onChanged('');
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: _changes,
      builder: (context, _) {
        final focused = widget.focusNode.hasFocus;
        return AnimatedContainer(
          duration: Motion.move,
          curve: Motion.ease,
          width: (widget.wide ? 200 : 150) + (focused ? 40 : 0),
          height: 34,
          child: Glass(
            focused: focused,
            child: Row(children: [
              const SizedBox(width: 11),
              Icon(CupertinoIcons.search, size: 15, color: p.secondary),
              const SizedBox(width: 7),
              Expanded(
                child: Actions(
                  actions: {
                    DismissIntent: CallbackAction<DismissIntent>(onInvoke: (_) {
                      widget.controller.text.isEmpty ? widget.focusNode.unfocus() : _clear();
                      return null;
                    }),
                  },
                  child: TextField(
                    controller: widget.controller,
                    focusNode: widget.focusNode,
                    onChanged: widget.onChanged,
                    style: Type.body.copyWith(color: p.text),
                    cursorHeight: 15,
                    cursorWidth: 1.5,
                    decoration: InputDecoration.collapsed(
                        hintText: 'Search', hintStyle: Type.body.copyWith(color: p.secondary)),
                  ),
                ),
              ),
              if (widget.controller.text.isNotEmpty)
                Pressable(
                  onTap: _clear,
                  label: 'Clear search',
                  builder: (_, hover, _) => Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(CupertinoIcons.xmark_circle_fill, size: 14, color: hover ? p.text : p.secondary),
                  ),
                )
              else
                const SizedBox(width: 12),
            ]),
          ),
        );
      },
    );
  }
}

/// Small switch, sized for a sidebar row.
class MiniSwitch extends StatelessWidget {
  const MiniSwitch({super.key, required this.value, required this.label, required this.onChanged});

  final bool value;
  final String label;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Pressable(
      onTap: onChanged,
      label: label,
      toggled: value,
      builder: (_, _, pressed) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
        child: AnimatedContainer(
          duration: Motion.quick,
          width: 28,
          height: 17,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: value ? p.accent : p.fillStrong,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: value ? Colors.transparent : p.line, width: 0.5, strokeAlign: BorderSide.strokeAlignOutside),
          ),
          child: AnimatedAlign(
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            duration: Motion.move,
            curve: Motion.spring,
            child: AnimatedContainer(
              duration: Motion.quick,
              width: pressed ? 15 : 13,
              height: 13,
              decoration: BoxDecoration(
                color: value ? p.onAccent : Colors.white,
                borderRadius: BorderRadius.circular(7),
                boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 2, offset: Offset(0, 1))],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The one filled button style, for the main action on a screen.
class MainButton extends StatelessWidget {
  const MainButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Pressable(
      onTap: onTap,
      label: label,
      radius: 18,
      builder: (_, hover, pressed) => AnimatedScale(
        scale: pressed ? 0.96 : 1,
        duration: Motion.move,
        curve: Motion.spring,
        child: AnimatedContainer(
          duration: Motion.quick,
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: hover ? Color.lerp(p.accent, p.background, 0.14) : p.accent,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(label, style: Type.body.copyWith(fontWeight: FontWeight.w600, color: p.onAccent)),
          ),
        ),
      ),
    );
  }
}
