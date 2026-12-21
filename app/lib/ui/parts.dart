import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// The round glass "open" button from the design: a soft, lit disc with a ↗ arrow.
class OrbButton extends StatefulWidget {
  const OrbButton({super.key, required this.onTap, required this.tooltip, this.size = 36, this.onColor = false});

  final VoidCallback onTap;
  final String tooltip;
  final double size;
  final bool onColor; // placed on a coloured card: white glass instead of light glass

  @override
  State<OrbButton> createState() => _OrbButtonState();
}

class _OrbButtonState extends State<OrbButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = widget.size;
    final glassTop = widget.onColor ? Colors.white.withValues(alpha: 0.42) : (p.isDark ? const Color(0xFF4A3A30) : Colors.white);
    final glassBottom =
        widget.onColor ? Colors.white.withValues(alpha: 0.12) : (p.isDark ? const Color(0xFF2E231C) : const Color(0xFFF1E6D5));
    final arrow = widget.onColor ? Colors.white : p.text;
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        label: widget.tooltip,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: AnimatedScale(
              scale: _hover ? 1.06 : 1,
              duration: const Duration(milliseconds: 140),
              child: Container(
                width: s,
                height: s,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.35, -0.45),
                    radius: 0.95,
                    colors: [glassTop, glassBottom],
                  ),
                  border: Border.all(
                      color: widget.onColor ? Colors.white.withValues(alpha: 0.7) : (p.isDark ? const Color(0xFF5A473B) : Colors.white),
                      width: 1),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: p.isDark ? 0.35 : 0.10), blurRadius: 10, offset: const Offset(0, 3)),
                  ],
                ),
                child: Icon(Icons.north_east_rounded, size: s * 0.42, color: arrow),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A thin wave through the values with dots on the two highest points.
class Sparkline extends StatelessWidget {
  const Sparkline({super.key, required this.values, required this.color, this.width = 120, this.height = 40});

  final List<int> values;
  final Color color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(width, height), painter: _WavePainter(values, color));
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.values, this.color);
  final List<int> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final maxV = math.max(1, values.reduce(math.max)).toDouble();
    final dx = size.width / (values.length - 1);
    final pts = [
      for (var i = 0; i < values.length; i++)
        Offset(i * dx, size.height - 4 - (values[i] / maxV) * (size.height - 8)),
    ];
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 0; i < pts.length - 1; i++) {
      final mid = (pts[i].dx + pts[i + 1].dx) / 2;
      path.cubicTo(mid, pts[i].dy, mid, pts[i + 1].dy, pts[i + 1].dx, pts[i + 1].dy);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round);
    final order = List<int>.generate(values.length, (i) => i)..sort((a, b) => values[b].compareTo(values[a]));
    for (final i in order.take(2)) {
      if (values[i] == 0) continue;
      canvas.drawCircle(pts[i], 3.5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.values != values || old.color != color;
}

/// Thin slanted bars, as in the design's "New models" card.
class TickBars extends StatelessWidget {
  const TickBars({super.key, required this.values, required this.color, this.width = 120, this.height = 40});

  final List<int> values;
  final Color color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(width, height), painter: _TickPainter(values, color));
}

class _TickPainter extends CustomPainter {
  _TickPainter(this.values, this.color);
  final List<int> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final base = size.height - 2;
    canvas.drawLine(Offset(0, base), Offset(size.width, base),
        Paint()
          ..color = color.withValues(alpha: 0.25)
          ..strokeWidth = 1);
    if (values.isEmpty) return;
    final maxV = math.max(1, values.reduce(math.max)).toDouble();
    final step = size.width / (values.length + 1);
    for (var i = 0; i < values.length; i++) {
      final h = 3 + (values[i] / maxV) * (size.height - 8);
      final x = step * (i + 1);
      canvas.drawLine(Offset(x - h * 0.22, base), Offset(x + h * 0.0, base - h),
          Paint()
            ..color = color.withValues(alpha: values[i] == 0 ? 0.3 : 0.85)
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.values != values || old.color != color;
}

/// Summary card: title, big number with a small "+N", a mini chart and the open button.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.title,
    required this.value,
    required this.delta,
    required this.chart,
    required this.onOpen,
    this.featured = false,
  });

  final String title;
  final int value;
  final String delta;
  final Widget chart;
  final VoidCallback onOpen;
  final bool featured; // the terracotta→apricot hero card

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final fg = featured ? Colors.white : p.text;
    return Container(
      height: 156,
      padding: const EdgeInsets.fromLTRB(20, 18, 18, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: featured
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: p.isDark ? const [Color(0xFFB5583A), Color(0xFF8E3F2A)] : const [Color(0xFFC0613F), Color(0xFF9E4A2E)],
              )
            : null,
        color: featured ? null : p.card,
        border: featured ? null : Border.all(color: p.hairline, width: 0.5),
        boxShadow: [
          BoxShadow(
            color: (featured ? p.accent : Colors.black).withValues(alpha: featured ? 0.22 : (p.isDark ? 0.22 : 0.035)),
            blurRadius: featured ? 28 : 22,
            spreadRadius: -6,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: fg))),
          OrbButton(onTap: onOpen, tooltip: 'Open $title', size: 40, onColor: featured),
        ]),
        const Spacer(),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('$value',
              style: TextStyle(fontSize: 44, fontWeight: FontWeight.w500, letterSpacing: -1.8, height: 1, color: fg)),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 26),
            child: Text(delta,
                style: TextStyle(fontSize: 13, color: featured ? Colors.white.withValues(alpha: 0.85) : p.secondary)),
          ),
          const Spacer(),
          chart,
        ]),
      ]),
    );
  }
}

/// macOS-style two-option segmented control.
class Segmented extends StatelessWidget {
  const Segmented({super.key, required this.labels, required this.index, required this.onChanged});

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: p.field, borderRadius: BorderRadius.circular(9)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < labels.length; i++)
          Semantics(
            button: true,
            selected: i == index,
            child: GestureDetector(
              onTap: () => onChanged(i),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == index ? p.card : Colors.transparent,
                    borderRadius: BorderRadius.circular(7),
                    boxShadow: i == index
                        ? [BoxShadow(color: Colors.black.withValues(alpha: 0.10), blurRadius: 3, offset: const Offset(0, 1))]
                        : null,
                  ),
                  child: Text(labels[i],
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: i == index ? FontWeight.w600 : FontWeight.w500,
                          color: i == index ? p.text : p.secondary)),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
