import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noir/cache.dart';
import 'package:noir/settings.dart';
import 'package:noir/store.dart';
import 'package:noir/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({
      'ageConfirmed': true,
      'themeMode': 'dark',
    });
    await Store.instance.init();
    tmp = await Directory.systemTemp.createTemp('noir_cache_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => tmp.path,
    );
  });

  tearDownAll(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('clearAllCaches deletes owned dirs and size drops to zero', () async {
    final search = Directory('${tmp.path}/noir_search');
    await search.create(recursive: true);
    await File('${search.path}/a.json').writeAsBytes(List.filled(2048, 1));
    final thumbs = Directory('${tmp.path}/noirThumbs');
    await thumbs.create(recursive: true);
    await File('${thumbs.path}/b.jpg').writeAsBytes(List.filled(4096, 2));

    expect(await cacheSizeBytes(), greaterThanOrEqualTo(6144));
    final remaining = await clearAllCaches();
    expect(remaining, 0);
    expect(await cacheSizeBytes(), 0);
  });

  testWidgets('autoplay subtitle fits, not truncated', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: noirTheme(Brightness.dark),
      home: const Scaffold(body: SettingsPage()),
    ));
    await tester.pump();
    expect(find.text('When a video opens'), findsOneWidget);
    expect(find.textContaining('and what follows'), findsNothing);
  });
}
