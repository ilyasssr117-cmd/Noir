import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noir/dock.dart';
import 'package:noir/theme.dart';
import 'package:noir/widgets.dart';

void main() {
  testWidgets('PageBar sits fully above the floating dock', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 59, bottom: 34);
    addTearDown(tester.view.reset);

    var tapped = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              // Short page: pager is the last item, dock floats over it.
              CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        PageBar(
                          page: 2,
                          maxPage: 3,
                          onPage: (p) => tapped = p,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: NoirDock(
                  selected: NoirTab.search,
                  onSelect: _noop,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    // Dock top edge: bottom gap (34-4=30) + dock height above 844.
    const dockTop = 844 - 30 - N.dockBar;
    for (final label in ['1', '2', '3']) {
      final rect = tester.getRect(find.text(label));
      expect(rect.bottom, lessThanOrEqualTo(dockTop),
          reason: 'page $label must clear the dock');
    }
    // Tappable: not covered by the dock.
    await tester.tap(find.text('3'));
    expect(tapped, 3);

    // Dock labels always visible.
    for (final label in ['Home', 'Search', 'Library', 'Settings']) {
      expect(find.text(label), findsOneWidget);
    }
  });
}

void _noop(NoirTab _) {}
