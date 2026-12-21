import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Golden Hour palette. Light follows the approved design; dark is its warm night version.
/// The app follows the Mac's light/dark setting.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.window,
    required this.sidebar,
    required this.card,
    required this.hover,
    required this.selected,
    required this.hairline,
    required this.text,
    required this.secondary,
    required this.tertiary,
    required this.accent,
    required this.accent2,
    required this.field,
    required this.isDark,
  });

  final Color window; // main background (cream)
  final Color sidebar;
  final Color card; // story list and stat cards
  final Color hover;
  final Color selected;
  final Color hairline;
  final Color text; // cocoa
  final Color secondary;
  final Color tertiary;
  final Color accent; // terracotta
  final Color accent2; // apricot
  final Color field;
  final bool isDark;

  static const light = Palette(
    window: Color(0xFFFBF5EC),
    sidebar: Color(0xFFF3E8D6),
    card: Color(0xFFFFFFFF),
    hover: Color(0xFFFAF2E6),
    selected: Color(0xFFEADCC6),
    hairline: Color(0xFFEADFCF),
    text: Color(0xFF3A2A1E),
    secondary: Color(0xFF75604F),
    tertiary: Color(0xFFA08A77),
    accent: Color(0xFFB95A3D),
    accent2: Color(0xFFE0A45E),
    field: Color(0xFFF1E6D5),
    isDark: false,
  );

  static const dark = Palette(
    window: Color(0xFF1D1612),
    sidebar: Color(0xFF241B16),
    card: Color(0xFF2A201A),
    hover: Color(0xFF31261F),
    selected: Color(0xFF3B2D24),
    hairline: Color(0xFF3A2D25),
    text: Color(0xFFF6EBDD),
    secondary: Color(0xFFBDA894),
    tertiary: Color(0xFF8C7766),
    accent: Color(0xFFE08A5E),
    accent2: Color(0xFFE9B36F),
    field: Color(0xFF2E231C),
    isDark: true,
  );

  static Palette of(BuildContext context) => Theme.of(context).extension<Palette>()!;

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(ThemeExtension<Palette>? other, double t) => t < 0.5 ? this : (other as Palette? ?? this);
}

ThemeData buildTheme(Brightness brightness) {
  final p = brightness == Brightness.light ? Palette.light : Palette.dark;
  final base = ThemeData(
    brightness: brightness,
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: p.accent, brightness: brightness, primary: p.accent),
    scaffoldBackgroundColor: p.window,
    splashFactory: NoSplash.splashFactory,
    hoverColor: Colors.transparent,
    highlightColor: Colors.transparent,
  );
  return base.copyWith(
    extensions: [p],
    textTheme: base.textTheme.apply(bodyColor: p.text, displayColor: p.text),
    dividerColor: p.hairline,
    textSelectionTheme: TextSelectionThemeData(cursorColor: p.accent, selectionColor: p.accent.withValues(alpha: 0.25)),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 500),
      decoration: BoxDecoration(color: p.text, borderRadius: BorderRadius.circular(6)),
      textStyle: TextStyle(fontSize: 12, color: p.window),
    ),
  );
}

/// Category colours, toned to the Golden Hour palette, and icons.
class CategoryStyle {
  const CategoryStyle(this.light, this.dark, this.icon);
  final Color light;
  final Color dark;
  final IconData icon;

  Color color(BuildContext context) => Palette.of(context).isDark ? dark : light;

  static const _styles = {
    'updates': CategoryStyle(Color(0xFF4F7A8C), Color(0xFF86AEC0), Icons.bolt_rounded),
    'leaders': CategoryStyle(Color(0xFFA8761C), Color(0xFFDDAA4D), Icons.workspace_premium_rounded),
    'models': CategoryStyle(Color(0xFF627E4C), Color(0xFF9AB781), Icons.memory_rounded),
    'startups': CategoryStyle(Color(0xFFB95A3D), Color(0xFFE08A5E), Icons.trending_up_rounded),
    'podcasts': CategoryStyle(Color(0xFF7C5E8C), Color(0xFFB096C0), Icons.mic_rounded),
  };

  static CategoryStyle of(String id) =>
      _styles[id] ?? const CategoryStyle(Color(0xFF8E7B6B), Color(0xFFB8A595), Icons.article_rounded);
}

String timeAgo(DateTime t) {
  final d = DateTime.now().toUtc().difference(t.toUtc());
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 48) return '${d.inHours}h ago';
  return '${d.inDays}d ago';
}

String todayLabel([DateTime? now]) {
  const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  const months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];
  final d = now ?? DateTime.now();
  return '${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]}';
}

Future<void> openLink(String url) async {
  final uri = Uri.tryParse(url);
  if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
}
