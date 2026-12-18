// Characterization of the official SDK extension point.
// Native geometry acceptance is a separate, real UIKit check.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_size_adapter/screen_size_adapter.dart';

class _ObservingControl with TextInputControl {
  int selectionUpdates = 0;
  int transformUpdates = 0;
  List<SelectionRect> rects = [];

  @override
  void setSelectionRects(List<SelectionRect> value) {
    selectionUpdates++;
    rects = List.of(value);
  }

  @override
  void setEditableSizeAndTransform(Size size, Matrix4 transform) {
    transformUpdates++;
  }
}

String _lastInputType(WidgetTester tester) {
  final client =
      tester.testTextInput.log
              .lastWhere((call) => call.method == 'TextInput.setClient')
              .arguments
          as List;
  return ((client[1] as Map)['inputType'] as Map)['name'] as String;
}

void main() {
  testWidgets(
    'custom control does not replace geometry and changes next keyboard type',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final first = TextEditingController(text: 'hello');
      final second = TextEditingController(text: 'next');
      final firstFocus = FocusNode();
      final secondFocus = FocusNode();
      final control = _ObservingControl();
      addTearDown(() {
        TextInput.restorePlatformInputControl();
        debugDefaultTargetPlatformOverride = null;
        first.dispose();
        second.dispose();
        firstFocus.dispose();
        secondFocus.dispose();
      });
      await tester.pumpWidget(
        ScreenSizeAdapter(
          config: const ScreenSizeAdapterConfig(
            designSize: Size(400, 300),
            scaleAxis: ScaleAxis.width,
            enableDesktopScaling: true,
          ),
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  TextField(controller: first, focusNode: firstFocus),
                  TextField(controller: second, focusNode: secondFocus),
                ],
              ),
            ),
          ),
        ),
      );
      firstFocus.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(_lastInputType(tester), 'TextInputType.text');
      TextInput.setInputControl(control);
      first.text = 'hello changed';
      await tester.pump();
      await tester.pump();
      expect(control.selectionUpdates, greaterThan(0));
      // Platform messages intentionally carry local glyph boxes. Observing the
      // same callback cannot replace their delivery or native interpretation.
      final wire =
          tester.testTextInput.log
                  .lastWhere(
                    (call) =>
                        (call.method == 'TextInput.setSelectionRects' ||
                            call.method == 'Scribble.setSelectionRects'),
                  )
                  .arguments
              as List;
      final glyph = control.rects.first;
      final delivered = wire.first as List;
      final nativeMessageRect = Rect.fromLTWH(
        (delivered[0] as num).toDouble(),
        (delivered[1] as num).toDouble(),
        (delivered[2] as num).toDouble(),
        (delivered[3] as num).toDouble(),
      );
      expect(nativeMessageRect, glyph.bounds);
      final editable = tester.state<EditableTextState>(
        find.byType(EditableText).first,
      );
      final expectedRect = MatrixUtils.transformRect(
        editable.renderEditable.getTransformTo(null),
        glyph.bounds,
      ).shift(-editable.renderEditable.localToGlobal(Offset.zero));
      expect(expectedRect.width, closeTo(glyph.bounds.width * 2, .001));
      expect(nativeMessageRect, isNot(expectedRect));
      secondFocus.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(_lastInputType(tester), 'TextInputType.none');
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets('restoring platform control also removes geometry observer', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final controller = TextEditingController(text: 'first');
    final focus = FocusNode();
    final control = _ObservingControl();
    addTearDown(() {
      TextInput.restorePlatformInputControl();
      debugDefaultTargetPlatformOverride = null;
      controller.dispose();
      focus.dispose();
    });
    TextInput.setInputControl(control);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TextField(controller: controller, focusNode: focus),
        ),
      ),
    );
    focus.requestFocus();
    await tester.pump();
    await tester.pump();
    expect(control.selectionUpdates, greaterThan(0));
    final previous = control.selectionUpdates;
    TextInput.restorePlatformInputControl();
    tester.testTextInput.log.clear();
    controller.text = 'different text';
    await tester.pump();
    await tester.pump();
    expect(control.selectionUpdates, previous);
    expect(
      tester.testTextInput.log.where(
        (call) =>
            (call.method == 'TextInput.setSelectionRects' ||
                call.method == 'Scribble.setSelectionRects'),
      ),
      isNotEmpty,
    );
    focus.unfocus();
    await tester.pump();
    focus.requestFocus();
    await tester.pump();
    expect(_lastInputType(tester), 'TextInputType.text');
    expect(control.selectionUpdates, previous);
    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });
}
