import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ai/ai_summaries.dart';
import 'app_state.dart';
import 'news_repository.dart';
import 'ui/accessibility.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final state = AppState(prefs, NewsRepository(prefs));
  final ai = AiSummaries(prefs);
  await watchDisplaySettings();
  // "Settings…" in the Mac's app menu.
  const MethodChannel('eosyn/menu').setMethodCallHandler((call) async {
    if (call.method == 'settings') state.openSettings();
  });
  runApp(EosynApp(state: state, ai: ai));
  unawaited(ai.load());
  await state.init();
}

class EosynApp extends StatelessWidget {
  const EosynApp({super.key, required this.state, required this.ai});

  final AppState state;
  final AiSummaries ai;

  @override
  Widget build(BuildContext context) {
    return AiScope(
      notifier: ai,
      child: ValueListenableBuilder(
        valueListenable: displaySettings,
        builder: (_, display, _) => MaterialApp(
          title: 'Eosyn',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light, increaseContrast: display.increaseContrast),
          darkTheme: buildTheme(Brightness.dark, increaseContrast: display.increaseContrast),
          themeMode: ThemeMode.system, // follows the Mac's light/dark setting
          home: ListenableBuilder(
            listenable: state,
            builder: (_, _) => HomePage(state: state, ai: ai),
          ),
        ),
      ),
    );
  }
}
