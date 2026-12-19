import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noir/player_controls.dart';

void main() {
  test('skip accumulates same side, restarts on switch', () {
    expect(accumulateSkip(0, null, true), 10);
    expect(accumulateSkip(10, true, true), 20);
    expect(accumulateSkip(20, true, true), 30);
    expect(accumulateSkip(30, true, false), 10);
    expect(accumulateSkip(10, false, false), 20);
  });

  testWidgets('+10 indicator sits on right half, -10 on left',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SeekFlash('+10s', forward: true)),
      ),
    );
    final right = tester.getCenter(find.text('+10s'));
    expect(right.dx, greaterThan(200));
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SeekFlash('-10s', forward: false)),
      ),
    );
    final left = tester.getCenter(find.text('-10s'));
    expect(left.dx, lessThan(200));
  });
}
