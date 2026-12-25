import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:url_launcher/url_launcher.dart';

import 'accessibility.dart';

/// Graphite palette. Every colour is a role, and the only accent is ink itself, so
/// photographs and headlines carry the colour. Follows the Mac's light/dark setting.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.background,
    required this.sidebar,
    required this.raised,
    required this.glass,
    required this.glassEdge,
    required this.text,
    required this.secondary,
    required this.tertiary,
    required this.line,
    required this.fill,
    required this.fillStrong,
    required this.accent,
    required this.onAccent,
    required this.success,
    required this.warning,
    required this.isDark,
  });

  final Color background; // reading surface, always solid
  final Color sidebar; // used where the system has no glass (Windows)
  final Color raised; // placeholders behind images
  final Color glass; // tint of the floating toolbar controls
  final Color glassEdge; // lit edge of the glass
  final Color text;
  final Color secondary;
  final Color tertiary; // icons only, never body text
  final Color line;
  final Color fill; // hover
  final Color fillStrong; // pressed and selected
  final Color accent; // switches, main buttons, focus ring
  final Color onAccent;
  final Color success;
  final Color warning;
  final bool isDark;

  static const light = Palette(
    background: Color(0xFFFFFFFF),
    sidebar: Color(0xFFF2F2F4),
    raised: Color(0xFFF2F2F4),
    glass: Color(0xB8FFFFFF),
    glassEdge: Color(0x1F000000),
    text: Color(0xFF1D1D1F),
    secondary: Color(0xFF5F5F65),
    tertiary: Color(0xFF85858B),
    line: Color(0x17000000),
    fill: Color(0x0D000000),
    fillStrong: Color(0x1A000000),
    accent: Color(0xFF1D1D1F),
    onAccent: Color(0xFFFFFFFF),
    success: Color(0xFF23723C),
    warning: Color(0xFF8F5A00),
    isDark: false,
  );

  static const dark = Palette(
    background: Color(0xFF1D1D1F),
    sidebar: Color(0xFF29292B),
    raised: Color(0xFF29292B),
    glass: Color(0x8048484C),
    glassEdge: Color(0x2EFFFFFF),
    text: Color(0xFFF4F4F6),
    secondary: Color(0xFFB0B0B7),
    tertiary: Color(0xFF85858C),
    line: Color(0x1CFFFFFF),
    fill: Color(0x14FFFFFF),
    fillStrong: Color(0x29FFFFFF),
    accent: Color(0xFFF4F4F6),
    onAccent: Color(0xFF1D1D1F),
    success: Color(0xFF6FCF8A),
    warning: Color(0xFFF2B84B),
    isDark: true,
  );

  static Palette of(BuildContext context) => Theme.of(context).extension<Palette>()!;

  /// For the Mac's Increase Contrast setting.
  Palette get highContrast => copyWith(
        secondary: Color.lerp(secondary, text, 0.6),
        tertiary: secondary,
        line: text.withValues(alpha: 0.45),
        glassEdge: text.withValues(alpha: 0.6),
      );

  @override
  Palette copyWith({Color? secondary, Color? tertiary, Color? line, Color? glassEdge}) => Palette(
        background: background,
        sidebar: sidebar,
        raised: raised,
        glass: glass,
        glassEdge: glassEdge ?? this.glassEdge,
        text: text,
        secondary: secondary ?? this.secondary,
        tertiary: tertiary ?? this.tertiary,
        line: line ?? this.line,
        fill: fill,
        fillStrong: fillStrong,
        accent: accent,
        onAccent: onAccent,
        success: success,
        warning: warning,
        isDark: isDark,
      );

  @override
  Palette lerp(ThemeExtension<Palette>? other, double t) {
    if (other is! Palette) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      background: mix(background, other.background),
      sidebar: mix(sidebar, other.sidebar),
      raised: mix(raised, other.raised),
      glass: mix(glass, other.glass),
      glassEdge: mix(glassEdge, other.glassEdge),
      text: mix(text, other.text),
      secondary: mix(secondary, other.secondary),
      tertiary: mix(tertiary, other.tertiary),
      line: mix(line, other.line),
      fill: mix(fill, other.fill),
      fillStrong: mix(fillStrong, other.fillStrong),
      accent: mix(accent, other.accent),
      onAccent: mix(onAccent, other.onAccent),
      success: mix(success, other.success),
      warning: mix(warning, other.warning),
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

/// Corner radii: photos, then rows and thumbnails, then small controls inside them.
abstract final class Corner {
  static const photo = 16.0;
  static const row = 12.0;
  static const item = 10.0;
}

/// Text sizes and weights. The system font (SF Pro on the Mac) supplies the optical sizes.
abstract final class Type {
  static const section = TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.35, height: 1.25);
  static const title = TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.2, height: 1.25);
  static const lead = TextStyle(fontSize: 15, letterSpacing: -0.15, height: 1.5);
  static const headline = TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: -0.08, height: 1.32);
  static const body = TextStyle(fontSize: 13, letterSpacing: -0.08, height: 1.4);
  static const caption = TextStyle(fontSize: 12, letterSpacing: 0, height: 1.35);
}

/// One set of timings for the whole app. Everything is instant with Reduce Motion on.
abstract final class Motion {
  static const Curve ease = Cubic(0.3, 0.7, 0.2, 1);
  static const Curve spring = _SpringCurve();

  static bool get reduced => displaySettings.value.reduceMotion;
  static Duration _ms(int ms) => reduced ? Duration.zero : Duration(milliseconds: ms);

  static Duration get quick => _ms(150); // hover and press
  static Duration get move => _ms(420); // things that travel, with [spring]
  static Duration get page => _ms(280); // switching views
}

/// A gentle spring, like the system's: a small overshoot, then it settles.
class _SpringCurve extends Curve {
  const _SpringCurve();

  static final _sim = SpringSimulation(
      SpringDescription.withDurationAndBounce(duration: const Duration(milliseconds: 550), bounce: 0.2), 0, 1, 0);

  @override
  double transformInternal(double t) => _sim.x(t) + t * (1 - _sim.x(1));
}

/// The Mac window puts system glass behind the sidebar, so the app must not paint over it.
bool get hasNativeGlass => defaultTargetPlatform == TargetPlatform.macOS;

ThemeData buildTheme(Brightness brightness, {bool increaseContrast = false}) {
  final base0 = brightness == Brightness.light ? Palette.light : Palette.dark;
  final p = increaseContrast ? base0.highContrast : base0;
  final base = ThemeData(
    brightness: brightness,
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF77777D), brightness: brightness, primary: p.accent),
    scaffoldBackgroundColor: hasNativeGlass ? Colors.transparent : p.sidebar,
    splashFactory: NoSplash.splashFactory,
    hoverColor: Colors.transparent,
    highlightColor: Colors.transparent,
  );
  return base.copyWith(
    extensions: [p],
    textTheme: base.textTheme.apply(bodyColor: p.text, displayColor: p.text),
    textSelectionTheme: TextSelectionThemeData(cursorColor: p.accent, selectionColor: p.accent.withValues(alpha: 0.22)),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 600),
      decoration: BoxDecoration(color: p.text, borderRadius: BorderRadius.circular(6)),
      textStyle: Type.caption.copyWith(color: p.background),
    ),
  );
}

IconData categoryIcon(String id) => switch (id) {
      'updates' => CupertinoIcons.bolt,
      'leaders' => CupertinoIcons.person,
      'models' => CupertinoIcons.cube,
      'startups' => CupertinoIcons.rocket,
      'podcasts' => CupertinoIcons.mic,
      _ => CupertinoIcons.doc_text,
    };

String timeAgo(DateTime t) {
  final d = DateTime.now().toUtc().difference(t.toUtc());
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 48) return '${d.inHours}h ago';
  return '${d.inDays}d ago';
}

/// Tests replace this to see which link was opened.
@visibleForTesting
Future<void> Function(Uri uri)? openLinkOverride;

Future<void> openLink(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  final override = openLinkOverride;
  if (override != null) return override(uri);
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}
