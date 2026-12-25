import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'news_repository.dart';
import 'ui/accessibility.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final state = AppState(prefs, NewsRepository(prefs));
  await watchDisplaySettings();
  runApp(EosynApp(state: state));
  await state.init();
}

class EosynApp extends StatelessWidget {
  const EosynApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: displaySettings,
      builder: (_, display, _) => MaterialApp(
        title: 'Eosyn',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light, increaseContrast: display.increaseContrast),
        darkTheme: buildTheme(Brightness.dark, increaseContrast: display.increaseContrast),
        themeMode: ThemeMode.system, // follows the Mac's light/dark setting
        home: ListenableBuilder(
          listenable: state,
          builder: (_, _) => HomePage(state: state),
        ),
      ),
    );
  }
}
