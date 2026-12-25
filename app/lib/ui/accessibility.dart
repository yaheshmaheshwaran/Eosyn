import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The Mac's accessibility display settings, sent by MainFlutterWindow.swift.
/// On other platforms the defaults apply.
@immutable
class DisplaySettings {
  const DisplaySettings({this.reduceMotion = false, this.reduceTransparency = false, this.increaseContrast = false});

  final bool reduceMotion;
  final bool reduceTransparency;
  final bool increaseContrast;
}

final displaySettings = ValueNotifier(const DisplaySettings());

const _channel = MethodChannel('eosyn/display');

Future<void> watchDisplaySettings() async {
  if (defaultTargetPlatform != TargetPlatform.macOS) return;
  _channel.setMethodCallHandler((call) async => _apply(call.arguments));
  try {
    _apply(await _channel.invokeMethod<Object?>('get'));
  } on MissingPluginException {
    // Older window code: keep the defaults.
  }
}

void _apply(Object? value) {
  if (value is! Map) return;
  displaySettings.value = DisplaySettings(
    reduceMotion: value['reduceMotion'] == true,
    reduceTransparency: value['reduceTransparency'] == true,
    increaseContrast: value['increaseContrast'] == true,
  );
}
