import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_size_adapter/screen_size_adapter.dart';

import 'root_viewport_contract_test.dart' show configAt;
import 'root_viewport_test.dart' show nativeView;

Future<void> wheel(WidgetTester tester, double delta) async {
  await tester.sendEventToBinding(
    PointerScrollEvent(
      position: const Offset(100, 500),
      scrollDelta: Offset(0, delta),
      kind: PointerDeviceKind.mouse,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('default ListView wheel scales with the complete viewport', (
    tester,
  ) async {
    nativeView(tester);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    const marker = ValueKey('marker');
    await tester.pumpWidget(
      ScreenSizeAdapter(
        config: configAt(2),
        child: MaterialApp(
          home: ListView.builder(
            controller: scroll,
            itemExtent: 40,
            itemCount: 200,
            itemBuilder: (_, i) => Text('row $i', key: i == 6 ? marker : null),
          ),
        ),
      ),
    );
    final before = tester.getTopLeft(find.byKey(marker));
    await wheel(tester, 60);
    expect(scroll.offset, closeTo(60, 0.001));
    expect(
      before.dy - tester.getTopLeft(find.byKey(marker)).dy,
      closeTo(120, 0.001),
    );
  });

  for (final scale in [0.75, 1.25, 2.0]) {
    testWidgets('default NestedScrollView wheel follows scale $scale', (
      tester,
    ) async {
      nativeView(tester);
      final key = GlobalKey<NestedScrollViewState>();
      final outer = ScrollController();
      addTearDown(outer.dispose);
      const marker = ValueKey('marker');
      await tester.pumpWidget(
        ScreenSizeAdapter(
          config: configAt(scale),
          child: MaterialApp(
            home: NestedScrollView(
              key: key,
              controller: outer,
              headerSliverBuilder:
                  (_, _) => [
                    const SliverToBoxAdapter(child: SizedBox(height: 100)),
                  ],
              body: ListView.builder(
                itemExtent: 30,
                itemCount: 100,
                itemBuilder:
                    (_, i) => Text('row $i', key: i == 6 ? marker : null),
              ),
            ),
          ),
        ),
      );
      final before = tester.getTopLeft(find.byKey(marker));
      await wheel(tester, 60);
      expect(
        outer.offset + key.currentState!.innerController.offset,
        closeTo(60, 0.001),
      );
      expect(
        before.dy - tester.getTopLeft(find.byKey(marker)).dy,
        closeTo(60 * scale, 0.001),
      );
      // The second input crosses the outer header into the inner list.
      await wheel(tester, 90);
      expect(
        outer.offset + key.currentState!.innerController.offset,
        closeTo(150, 0.001),
      );
      expect(key.currentState!.innerController.offset, greaterThan(0));
      expect(
        before.dy - tester.getTopLeft(find.byKey(marker)).dy,
        closeTo(150 * scale, 0.001),
      );
    });
  }
}
