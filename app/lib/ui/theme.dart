import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// macOS-style colours for light and dark mode. The app follows the Mac's setting.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.window,
    required this.sidebar,
    required this.hover,
    required this.selected,
    required this.hairline,
    required this.text,
    required this.secondary,
    required this.tertiary,
    required this.accent,
    required this.field,
  });

  final Color window;
  final Color sidebar;
  final Color hover;
  final Color selected;
  final Color hairline;
  final Color text;
  final Color secondary;
  final Color tertiary;
  final Color accent;
  final Color field;

  static const light = Palette(
    window: Color(0xFFFFFFFF),
    sidebar: Color(0xFFF4F4F6),
    hover: Color(0xFFF5F5F7),
    selected: Color(0xFFE3E3E8),
    hairline: Color(0xFFE5E5EA),
    text: Color(0xFF1D1D1F),
    secondary: Color(0xFF6E6E73),
    tertiary: Color(0xFFA1A1A6),
    accent: Color(0xFF007AFF),
    field: Color(0xFFEDEDF0),
  );

  static const dark = Palette(
    window: Color(0xFF1E1E1E),
    sidebar: Color(0xFF262628),
    hover: Color(0xFF2A2A2C),
    selected: Color(0xFF3A3A3C),
    hairline: Color(0xFF38383A),
    text: Color(0xFFF5F5F7),
    secondary: Color(0xFF98989D),
    tertiary: Color(0xFF6E6E73),
    accent: Color(0xFF0A84FF),
    field: Color(0xFF2C2C2E),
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
    colorSchemeSeed: p.accent,
    scaffoldBackgroundColor: p.window,
    splashFactory: NoSplash.splashFactory,
    hoverColor: Colors.transparent,
    highlightColor: Colors.transparent,
  );
  return base.copyWith(
    extensions: [p],
    textTheme: base.textTheme.apply(bodyColor: p.text, displayColor: p.text),
    dividerColor: p.hairline,
    tooltipTheme: TooltipThemeData(waitDuration: const Duration(milliseconds: 500), textStyle: TextStyle(fontSize: 12, color: p.window)),
  );
}

/// Category look: colour (Apple system colours) and icon.
class CategoryStyle {
  const CategoryStyle(this.color, this.icon);
  final Color color;
  final IconData icon;

  static const _styles = {
    'updates': CategoryStyle(Color(0xFF0A84FF), Icons.bolt_rounded),
    'leaders': CategoryStyle(Color(0xFFFF9F0A), Icons.workspace_premium_rounded),
    'models': CategoryStyle(Color(0xFF30C759), Icons.memory_rounded),
    'startups': CategoryStyle(Color(0xFFFF375F), Icons.rocket_launch_rounded),
    'podcasts': CategoryStyle(Color(0xFFBF5AF2), Icons.mic_rounded),
  };

  static CategoryStyle of(String id) => _styles[id] ?? const CategoryStyle(Color(0xFF8E8E93), Icons.article_rounded);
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
