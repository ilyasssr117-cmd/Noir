import 'package:flutter/services.dart';

/// Orientation policy, same as reference: portrait browsing on phone,
/// content-aware immersive player (landscape unless portrait video).
Future<void> applyBrowseOrientation() async {
  try {
    await SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  } catch (_) {}
}

Future<void> applyPlayerOrientation({bool portrait = false}) async {
  try {
    await SystemChrome.setPreferredOrientations(portrait
        ? const [DeviceOrientation.portraitUp]
        : const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  } catch (_) {}
}
