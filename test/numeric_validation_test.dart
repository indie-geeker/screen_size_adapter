import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_size_adapter/screen_size_adapter.dart';

import 'root_viewport_test.dart' show nativeView;

void main() {
  for (final axis in ScaleAxis.values) {
    test('$axis applies maxScale before rejecting ratio overflow', () {
      expect(
        ScreenSizeAdapter.computeScale(
          origin: const Size(800, 600),
          config: ScreenSizeAdapterConfig(
            designSize: const Size(1e-308, 1e-308),
            scaleAxis: axis,
            maxScale: 2,
          ),
          isDesktop: false,
        ),
        2,
      );
    });

    test('$axis applies minScale before rejecting ratio underflow', () {
      expect(
        ScreenSizeAdapter.computeScale(
          origin: const Size(1e-308, 1e-308),
          config: ScreenSizeAdapterConfig(
            designSize: const Size(1e308, 1e308),
            scaleAxis: axis,
            minScale: 0.5,
          ),
          isDesktop: false,
        ),
        0.5,
      );
    });
  }

  final invalidViews = [
    const Size(-1, 600),
    const Size(800, -1),
    const Size(800, double.nan),
    const Size(800, double.infinity),
  ];
  for (final origin in invalidViews) {
    test('rejects invalid view $origin even on unscaled desktop', () {
      expect(
        () => ScreenSizeAdapter.computeScale(
          origin: origin,
          config: const ScreenSizeAdapterConfig(designSize: Size(400, 300)),
          isDesktop: true,
        ),
        throwsArgumentError,
      );
    });
  }

  final invalidResults = [
    (
      label: 'ratio overflow without an upper bound',
      origin: const Size(800, 600),
      config: const ScreenSizeAdapterConfig(designSize: Size(1e-308, 300)),
    ),
    (
      label: 'ratio underflow without a lower bound',
      origin: const Size(1e-308, 600),
      config: const ScreenSizeAdapterConfig(designSize: Size(1e308, 300)),
    ),
    (
      label: 'layout overflow after clamping',
      origin: const Size(1e308, 600),
      config: const ScreenSizeAdapterConfig(
        designSize: Size(400, 300),
        maxScale: 1e-150,
      ),
    ),
    (
      label: 'non-zero layout underflow',
      origin: const Size(5e-324, 600),
      config: const ScreenSizeAdapterConfig(
        designSize: Size(400, 300),
        scaleAxis: ScaleAxis.height,
      ),
    ),
    (
      label: 'root transform determinant overflow',
      origin: const Size(800, 600),
      config: const ScreenSizeAdapterConfig(
        designSize: Size(400, 300),
        minScale: 1e200,
      ),
    ),
    (
      label: 'root transform determinant underflow',
      origin: const Size(800, 600),
      config: const ScreenSizeAdapterConfig(
        designSize: Size(400, 300),
        maxScale: 1e-200,
      ),
    ),
    (
      label: 'root transform inverse overflow',
      origin: const Size(800, 600),
      config: const ScreenSizeAdapterConfig(
        designSize: Size(400, 300),
        maxScale: 1e-160,
      ),
    ),
  ];
  for (final value in invalidResults) {
    test('rejects ${value.label}', () {
      expect(
        () => ScreenSizeAdapter.computeScale(
          origin: value.origin,
          config: value.config,
          isDesktop: false,
        ),
        throwsArgumentError,
      );
    });
  }

  test('metrics distinguish the reference design from available layout', () {
    final metrics = ScreenSizeMetrics(
      viewId: 1,
      originSize: const Size(430, 860),
      nativeDpr: 2,
      scale: 430 / 375,
    );
    expect(metrics.layoutSize, const Size(375, 750));
    expect(metrics.assetDpr, closeTo(2 * 430 / 375, 1e-9));
  });

  for (final density in [0.0, -1.0, double.nan, double.infinity]) {
    test('metrics reject invalid native density $density', () {
      expect(
        () => ScreenSizeMetrics(
          viewId: 1,
          originSize: const Size(800, 600),
          nativeDpr: density,
          scale: 1,
        ),
        throwsArgumentError,
      );
    });
  }

  for (final value in [
    (density: 1e200, scale: 1e150),
    (density: 5e-324, scale: 0.5),
  ]) {
    test('metrics reject unrepresentable asset density $value', () {
      expect(
        () => ScreenSizeMetrics(
          viewId: 1,
          originSize: const Size(800, 600),
          nativeDpr: value.density,
          scale: value.scale,
        ),
        throwsArgumentError,
      );
    });
  }

  testWidgets('clamped ratio overflow produces a usable root viewport', (
    tester,
  ) async {
    nativeView(tester);
    ScreenSizeMetrics? metrics;
    var taps = 0;
    await tester.pumpWidget(
      ScreenSizeAdapter(
        config: const ScreenSizeAdapterConfig(
          designSize: Size(1e-308, 300),
          maxScale: 2,
          enableDesktopScaling: true,
        ),
        child: Builder(
          builder: (context) {
            metrics = ScreenSizeAdapter.of(context);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: const SizedBox.expand(),
            );
          },
        ),
      ),
    );
    expect(metrics!.scale, 2);
    expect(metrics!.layoutSize, const Size(400, 300));
    await tester.tapAt(const Offset(799, 599));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disabled adapter bypasses unrepresentable scaling bounds', (
    tester,
  ) async {
    nativeView(tester);
    for (final config in [
      const ScreenSizeAdapterConfig(
        designSize: Size(400, 300),
        maxScale: 1e-308,
        enableDesktopScaling: true,
      ),
      const ScreenSizeAdapterConfig(
        designSize: Size(400, 300),
        minScale: 1e308,
        enableDesktopScaling: true,
      ),
    ]) {
      await tester.pumpWidget(
        ScreenSizeAdapter(
          enabled: false,
          config: config,
          child: Builder(
            builder: (context) {
              final metrics = ScreenSizeAdapter.of(context);
              expect(metrics.scale, 1);
              expect(metrics.layoutSize, const Size(800, 600));
              expect(MediaQuery.devicePixelRatioOf(context), 2);
              return const SizedBox.expand();
            },
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('disabled adapter still rejects invalid configuration', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ScreenSizeAdapter(
        enabled: false,
        config: ScreenSizeAdapterConfig(designSize: Size.zero),
        child: SizedBox(),
      ),
    );
    expect(tester.takeException(), isArgumentError);
  });

  testWidgets('temporarily empty view uses native metrics despite bounds', (
    tester,
  ) async {
    nativeView(tester, size: const Size(0, 600));
    await tester.pumpWidget(
      ScreenSizeAdapter(
        config: const ScreenSizeAdapterConfig(
          designSize: Size(400, 300),
          minScale: 2,
          enableDesktopScaling: true,
        ),
        child: Builder(
          builder: (context) {
            final metrics = ScreenSizeAdapter.of(context);
            expect(metrics.scale, 1);
            expect(metrics.layoutSize, const Size(0, 600));
            return const SizedBox.expand();
          },
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
