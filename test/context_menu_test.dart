import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_size_adapter/screen_size_adapter.dart';
import 'package:screen_size_adapter/src/internal/frame_callback_compat.dart';

import 'fixtures/text_field_compat.dart';
import 'root_viewport_contract_test.dart' show configAt;
import 'root_viewport_test.dart' show nativeView;

Future<EditableTextState> showMenu(
  WidgetTester tester, {
  double scale = 2,
  TextDirection direction = TextDirection.ltr,
  String text = 'hello world',
  TextSelection selection = const TextSelection(baseOffset: 1, extentOffset: 4),
  bool adapted = true,
  bool cupertino = false,
  bool selectable = false,
  bool nestedOverlay = false,
  int maxLines = 1,
  bool? selectAllOnFocus,
  ScrollController? scroll,
  ValueNotifier<ScreenSizeAdapterConfig>? configs,
  Widget Function(Widget child)? wrapContent,
}) async {
  nativeView(tester);
  final controller = TextEditingController(text: text);
  final focus = FocusNode();
  addTearDown(controller.dispose);
  addTearDown(focus.dispose);
  addTearDown(ContextMenuController.removeAny);
  final field =
      selectable
          ? SelectableText(
            text,
            focusNode: focus,
            textDirection: direction,
            style: const TextStyle(fontSize: 16),
            contextMenuBuilder: ScreenSizeAdapter.contextMenuBuilder,
          )
          : cupertino
          ? CupertinoTextField(
            controller: controller,
            focusNode: focus,
            textDirection: direction,
            contextMenuBuilder: ScreenSizeAdapter.contextMenuBuilder,
          )
          : textFieldWithFocusPolicy(
            controller: controller,
            focusNode: focus,
            textDirection: direction,
            style: const TextStyle(fontSize: 16),
            maxLines: maxLines,
            selectAllOnFocus: selectAllOnFocus,
            scrollController: scroll,
            contextMenuBuilder: ScreenSizeAdapter.contextMenuBuilder,
          );
  final fieldContent = Padding(
    padding: const EdgeInsets.only(left: 80, top: 100),
    child: SizedBox(width: 220, child: field),
  );
  final content = wrapContent?.call(fieldContent) ?? fieldContent;
  final body =
      nestedOverlay
          ? Padding(
            padding: const EdgeInsets.fromLTRB(20, 30, 10, 10),
            child: Overlay(
              initialEntries: [
                OverlayEntry(
                  builder:
                      (_) =>
                          Align(alignment: Alignment.topLeft, child: content),
                ),
              ],
            ),
          )
          : content;
  final app =
      cupertino
          ? CupertinoApp(home: CupertinoPageScaffold(child: body))
          : MaterialApp(home: Scaffold(body: body));
  await tester.pumpWidget(
    configs != null
        ? ValueListenableBuilder<ScreenSizeAdapterConfig>(
          valueListenable: configs,
          child: app,
          builder:
              (context, config, child) =>
                  ScreenSizeAdapter(config: config, child: child!),
        )
        : adapted
        ? ScreenSizeAdapter(config: configAt(scale), child: app)
        : app,
  );
  focus.requestFocus();
  await tester.pump();
  final state = tester.state<EditableTextState>(find.byType(EditableText));
  state.widget.controller.selection = selection;
  await tester.pump();
  expect(state.showToolbar(), isTrue);
  await tester.pumpAndSettle();
  return state;
}

TextSelectionToolbarAnchors menuAnchors(WidgetTester tester) {
  final material = find.byType(AdaptiveTextSelectionToolbar);
  return material.evaluate().isNotEmpty
      ? tester.widget<AdaptiveTextSelectionToolbar>(material).anchors
      : tester
          .widget<CupertinoAdaptiveTextSelectionToolbar>(
            find.byType(CupertinoAdaptiveTextSelectionToolbar),
          )
          .anchors;
}

Rect glyphBounds(EditableTextState state) => state.renderEditable
    .getBoxesForSelection(state.textEditingValue.selection)
    .map((box) => box.toRect())
    .reduce((a, b) => a.expandToInclude(b));

void expectAnchors(WidgetTester tester, EditableTextState state, Rect local) {
  final render = state.renderEditable;
  final viewport = Offset.zero & render.size;
  final clipped = Rect.fromLTRB(
    local.left.clamp(viewport.left, viewport.right),
    local.top.clamp(viewport.top, viewport.bottom),
    local.right.clamp(viewport.left, viewport.right),
    local.bottom.clamp(viewport.top, viewport.bottom),
  );
  final native = MatrixUtils.transformRect(
    render.getTransformTo(null),
    clipped,
  );
  final menu = find.byWidgetPredicate(
    (widget) =>
        widget is AdaptiveTextSelectionToolbar ||
        widget is CupertinoAdaptiveTextSelectionToolbar,
  );
  final overlay =
      Overlay.of(tester.element(menu)).context.findRenderObject()! as RenderBox;
  final anchors = menuAnchors(tester);
  expect(
    (overlay.localToGlobal(anchors.primaryAnchor) - native.topCenter).distance,
    lessThan(0.001),
  );
  expect(
    (overlay.localToGlobal(anchors.secondaryAnchor!) - native.bottomCenter)
        .distance,
    lessThan(0.001),
  );
}

void expectVisibleMenu(
  WidgetTester tester,
  EditableTextState state,
  double scale, {
  double windowWidth = 800,
}) {
  final layout = find.byWidgetPredicate(
    (widget) =>
        widget is CustomSingleChildLayout &&
        widget.delegate is TextSelectionToolbarLayoutDelegate,
  );
  final child =
      tester.renderObject<RenderCustomSingleChildLayoutBox>(layout).child!;
  final visible = MatrixUtils.transformRect(
    child.getTransformTo(null),
    Offset.zero & child.size,
  );
  final glyphs = MatrixUtils.transformRect(
    state.renderEditable.getTransformTo(null),
    glyphBounds(state),
  );
  final padding = 8 * scale;
  final expectedX = glyphs.center.dx.clamp(
    padding + visible.width / 2,
    windowWidth - padding - visible.width / 2,
  );
  expect(visible.center.dx, closeTo(expectedX, 0.001));
  expect(glyphs.top - visible.bottom, closeTo(8 * scale, 0.001));
  expect(visible.left, greaterThanOrEqualTo(0));
  expect(visible.right, lessThanOrEqualTo(windowWidth));
}

void main() {
  registerSecondaryMenuTrackingTests();
  testWidgets(
    'open menu follows controller replacement without changing the old selection',
    (tester) async {
      nativeView(tester);
      const original = TextSelection(baseOffset: 1, extentOffset: 4);
      final first = TextEditingController.fromValue(
        const TextEditingValue(text: 'hello world', selection: original),
      );
      final second = TextEditingController.fromValue(first.value);
      final active = ValueNotifier(first);
      final focus = FocusNode();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      addTearDown(active.dispose);
      addTearDown(focus.dispose);
      addTearDown(ContextMenuController.removeAny);
      await tester.pumpWidget(
        ScreenSizeAdapter(
          config: configAt(1.25),
          child: MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(80),
                child: ValueListenableBuilder<TextEditingController>(
                  valueListenable: active,
                  builder:
                      (_, controller, __) => textFieldWithFocusPolicy(
                        controller: controller,
                        focusNode: focus,
                        selectAllOnFocus: true,
                        contextMenuBuilder:
                            ScreenSizeAdapter.contextMenuBuilder,
                      ),
                ),
              ),
            ),
          ),
        ),
      );
      focus.requestFocus();
      await tester.pumpAndSettle();
      first.selection = original;
      await tester.pump();
      final state = tester.state<EditableTextState>(find.byType(EditableText));
      expect(state.showToolbar(), isTrue);
      await tester.pumpAndSettle();
      active.value = second;
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(EditableText)), same(state));
      const chosenByApp = TextSelection(baseOffset: 6, extentOffset: 11);
      second.selection = chosenByApp;
      final copy = tester.getSemantics(find.text('Copy').first);
      tester.binding.renderViews.single.owner!.semanticsOwner!.performAction(
        copy.id,
        SemanticsAction.focus,
      );
      await tester.pumpAndSettle();
      expect(second.selection, chosenByApp);
      expect(first.selection, original);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  for (final selectAll in [false, true]) {
    for (final returning in [false, true]) {
      testWidgets(
        'menu copies the latest application selection '
        '(selectAll=$selectAll, returning=$returning)',
        (tester) async {
          String? copied;
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            (call) async {
              if (call.method == 'Clipboard.setData') {
                copied = (call.arguments as Map)['text'] as String;
              }
              return call.method == 'Clipboard.hasStrings'
                  ? {'value': true}
                  : null;
            },
          );
          addTearDown(
            () => tester.binding.defaultBinaryMessenger
                .setMockMethodCallHandler(SystemChannels.platform, null),
          );
          final state = await showMenu(tester, selectAllOnFocus: selectAll);
          void focusCopy() {
            final button = tester.getSemantics(find.text('Copy').first);
            tester.binding.renderViews.single.owner!.semanticsOwner!
                .performAction(button.id, SemanticsAction.focus);
          }

          if (returning) {
            focusCopy();
            await tester.pumpAndSettle();
          }
          const chosenByApp = TextSelection(baseOffset: 6, extentOffset: 11);
          state.widget.controller.selection = chosenByApp;
          // Intentionally do not pump: applications can update the selection
          // and request focus together, before the menu has rebuilt.
          if (returning) {
            state.widget.focusNode.requestFocus();
          } else {
            focusCopy();
          }
          await tester.pumpAndSettle();
          expect(state.textEditingValue.selection, chosenByApp);
          final copy = tester.getSemantics(find.text('Copy').first);
          tester.binding.renderViews.single.owner!.semanticsOwner!
              .performAction(copy.id, SemanticsAction.tap);
          await tester.pumpAndSettle();
          expect(copied, 'world');
          expect(tester.takeException(), isNull);
        },
        skip: !selectAll && !supportsSelectAllOnFocus,
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );
    }
  }

  testWidgets(
    'later application edits invalidate a pending focus restoration',
    (tester) async {
      final state = await showMenu(tester, selectAllOnFocus: true);
      final controller = state.widget.controller;
      final focus = state.widget.focusNode;
      final selectAll = TextSelection(
        baseOffset: 0,
        extentOffset: controller.text.length,
      );
      void selectAllByApp() {
        if (focus.hasFocus && !focus.hasPrimaryFocus) {
          controller.selection = const TextSelection.collapsed(offset: 2);
          controller.selection = selectAll;
        }
      }

      focus.addListener(selectAllByApp);
      addTearDown(() => focus.removeListener(selectAllByApp));
      final copy = tester.getSemantics(find.text('Copy').first);
      tester.binding.renderViews.single.owner!.semanticsOwner!.performAction(
        copy.id,
        SemanticsAction.focus,
      );
      await tester.pumpAndSettle();
      expect(controller.selection, selectAll);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  for (final scale in [0.75, 1.25, 2.0]) {
    testWidgets('semantic menu paste inserts clipboard text at scale $scale', (
      tester,
    ) async {
      var reads = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.getData') {
            reads++;
            return {'text': '中文 😀'};
          }
          if (call.method == 'Clipboard.hasStrings') return {'value': true};
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final state = await showMenu(tester, scale: scale);
      final selection = state.textEditingValue.selection;
      final paste = tester.getSemantics(find.text('Paste').first);
      expect(paste.getSemanticsData().hasAction(SemanticsAction.focus), isTrue);
      tester.binding.renderViews.single.owner!.semanticsOwner!.performAction(
        paste.id,
        SemanticsAction.focus,
      );
      await tester.pumpAndSettle();
      expect(state.widget.focusNode.hasFocus, isTrue);
      expect(state.widget.focusNode.hasPrimaryFocus, isFalse);
      expect(state.textEditingValue.selection, selection);
      expect(find.text('Paste'), findsOneWidget);
      tester.binding.renderViews.single.owner!.semanticsOwner!.performAction(
        paste.id,
        SemanticsAction.tap,
      );
      await tester.pumpAndSettle();
      expect(reads, 1);
      expect(state.textEditingValue.text, 'h中文 😀o world');
      expect(
        state.textEditingValue.selection,
        TextSelection.collapsed(offset: 1 + '中文 😀'.length),
      );
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  }
  for (final scale in [0.75, 1.25, 2.0]) {
    for (final collapsed in [false, true]) {
      for (final viaKeyboard in [false, true]) {
        testWidgets('returning menu focus preserves selection before Backspace '
            'at $scale (collapsed=$collapsed, keyboard=$viaKeyboard)', (
          tester,
        ) async {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            (call) async =>
                call.method == 'Clipboard.hasStrings' ? {'value': true} : null,
          );
          addTearDown(
            () => tester.binding.defaultBinaryMessenger
                .setMockMethodCallHandler(SystemChannels.platform, null),
          );
          final selection =
              collapsed
                  ? const TextSelection.collapsed(offset: 4)
                  : const TextSelection(baseOffset: 1, extentOffset: 4);
          final state = await showMenu(
            tester,
            scale: scale,
            selection: selection,
          );
          final button = tester.getSemantics(
            find.text(collapsed ? 'Paste' : 'Cut').first,
          );
          tester.binding.renderViews.single.owner!.semanticsOwner!
              .performAction(button.id, SemanticsAction.focus);
          await tester.pumpAndSettle();
          expect(state.widget.focusNode.hasPrimaryFocus, isFalse);
          expect(state.textEditingValue.selection, selection);

          if (viaKeyboard) {
            await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          } else {
            state.widget.focusNode.requestFocus();
          }
          await tester.pumpAndSettle();
          expect(state.widget.focusNode.hasPrimaryFocus, isTrue);
          expect(state.textEditingValue.selection, selection);
          await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
          await tester.pumpAndSettle();
          expect(
            state.textEditingValue.text,
            collapsed ? 'helo world' : 'ho world',
          );
          expect(tester.takeException(), isNull);
        }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
      }
    }
  }

  for (final action in ['Copy', 'Cut']) {
    testWidgets('semantic menu $action keeps the original selected text', (
      tester,
    ) async {
      String? clipboard;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String;
          }
          if (call.method == 'Clipboard.hasStrings') return {'value': true};
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final state = await showMenu(tester, scale: 1.25);
      final button = tester.getSemantics(find.text(action).first);
      tester.binding.renderViews.single.owner!.semanticsOwner!.performAction(
        button.id,
        SemanticsAction.focus,
      );
      await tester.pumpAndSettle();
      tester.binding.renderViews.single.owner!.semanticsOwner!.performAction(
        button.id,
        SemanticsAction.tap,
      );
      await tester.pumpAndSettle();
      expect(clipboard, 'ell');
      expect(
        state.textEditingValue.text,
        action == 'Cut' ? 'ho world' : 'hello world',
      );
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  }

  for (final removeEditor in [false, true]) {
    testWidgets('focused menu releases safely (removeEditor=$removeEditor)', (
      tester,
    ) async {
      final otherFocus = FocusNode();
      addTearDown(otherFocus.dispose);
      final state = await showMenu(
        tester,
        wrapContent:
            (child) => Column(
              children: [
                child,
                Focus(focusNode: otherFocus, child: const Text('Other')),
              ],
            ),
      );
      final copy = tester.getSemantics(find.text('Copy').first);
      tester.binding.renderViews.single.owner!.semanticsOwner!.performAction(
        copy.id,
        SemanticsAction.focus,
      );
      await tester.pumpAndSettle();
      if (removeEditor) {
        await tester.pumpWidget(const SizedBox.shrink());
      } else {
        otherFocus.requestFocus();
      }
      await tester.pumpAndSettle();
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
      if (!removeEditor) {
        expect(otherFocus.hasPrimaryFocus, isTrue);
        expect(state.widget.focusNode.hasFocus, isFalse);
        expect(state.textEditingValue.text, 'hello world');
      }
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  }
  for (final scale in [0.75, 1.25, 2.0]) {
    testWidgets('menu follows parent paint transforms at scale $scale', (
      tester,
    ) async {
      final translation = ValueNotifier(Offset.zero);
      addTearDown(translation.dispose);
      final state = await showMenu(
        tester,
        scale: scale,
        wrapContent:
            (child) => ValueListenableBuilder<Offset>(
              valueListenable: translation,
              child: child,
              builder:
                  (_, offset, child) =>
                      Transform.translate(offset: offset, child: child),
            ),
      );
      for (final offset in [
        const Offset(30, 40),
        const Offset(-70, 10),
        Offset.zero,
      ]) {
        translation.value = offset;
        // Check the first painted frame, not just the final settled position.
        await tester.pump();
        if (passiveFrameScheduler(tester.binding.scheduleFrameCallback) ==
            null) {
          // Older SDKs detect paint movement after the frame and correct it
          // on the next one. Keep the bound explicit rather than settling.
          await tester.pump();
        }
        expectAnchors(tester, state, glyphBounds(state));
        expectVisibleMenu(tester, state, scale);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('menu follows outer desktop scrolling at scale $scale', (
      tester,
    ) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      final state = await showMenu(
        tester,
        scale: scale,
        wrapContent:
            (child) => SingleChildScrollView(
              controller: scroll,
              child: Column(children: [child, const SizedBox(height: 900)]),
            ),
      );
      Rect visibleMenu() {
        final layout = find.descendant(
          of: find.byType(AdaptiveTextSelectionToolbar),
          matching: find.byType(CustomSingleChildLayout),
        );
        final box =
            tester
                .renderObject<RenderCustomSingleChildLayoutBox>(layout)
                .child!;
        return MatrixUtils.transformRect(
          box.getTransformTo(null),
          Offset.zero & box.size,
        );
      }

      final before = visibleMenu();
      final initialOffset = scroll.offset;
      scroll.jumpTo(initialOffset + 40);
      await tester.pump();
      if (passiveFrameScheduler(tester.binding.scheduleFrameCallback) == null) {
        await tester.pump();
      }
      expectAnchors(tester, state, glyphBounds(state));
      expect(visibleMenu().top, closeTo(before.top - 40 * scale, 0.001));
      scroll.jumpTo(initialOffset);
      await tester.pump();
      if (passiveFrameScheduler(tester.binding.scheduleFrameCallback) == null) {
        await tester.pump();
      }
      expectAnchors(tester, state, glyphBounds(state));
      expect(visibleMenu(), before);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  }

  testWidgets('stationary menu settles and releases frame callbacks on close', (
    tester,
  ) async {
    final state = await showMenu(tester);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, isFalse);
    state.hideToolbar();
    await tester.pumpAndSettle();
    expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  for (final scale in [0.75, 1.0, 1.25, 2.0]) {
    for (final direction in TextDirection.values) {
      testWidgets('visible Flutter menu $direction at scale $scale', (
        tester,
      ) async {
        final state = await showMenu(
          tester,
          scale: scale,
          direction: direction,
          text: direction == TextDirection.rtl ? 'اختبار' : 'hello',
        );
        expectAnchors(tester, state, glyphBounds(state));
        expectVisibleMenu(tester, state, scale);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('menu works without an adapter', (tester) async {
    final state = await showMenu(tester, adapted: false);
    expectAnchors(tester, state, glyphBounds(state));
    expectVisibleMenu(tester, state, 1);
  });

  testWidgets('SelectableText uses the same menu builder', (tester) async {
    final state = await showMenu(tester, selectable: true);
    expectAnchors(tester, state, glyphBounds(state));
    expectVisibleMenu(tester, state, 2);
  });

  testWidgets(
    'nested translated Overlay uses actual menu Overlay coordinates',
    (tester) async {
      final state = await showMenu(tester, nestedOverlay: true);
      expectAnchors(tester, state, glyphBounds(state));
      expectVisibleMenu(tester, state, 2);
    },
  );

  testWidgets('menu after window resize uses current metrics', (tester) async {
    final state = await showMenu(tester);
    tester.view.physicalSize = const Size(1200, 1200);
    await tester.pumpAndSettle();
    // EditableText may dismiss its toolbar on native metric changes.
    if (find.byType(AdaptiveTextSelectionToolbar).evaluate().isEmpty) {
      expect(state.showToolbar(), isTrue);
      await tester.pumpAndSettle();
    }
    expectAnchors(tester, state, glyphBounds(state));
    expectVisibleMenu(tester, state, 1.5, windowWidth: 600);
  });

  testWidgets('collapsed selection anchors to the caret', (tester) async {
    final state = await showMenu(
      tester,
      selection: const TextSelection.collapsed(offset: 3),
    );
    expectAnchors(
      tester,
      state,
      state.renderEditable.getLocalRectForCaret(const TextPosition(offset: 3)),
    );
  });

  testWidgets('multiline mixed-direction selection has normalized bounds', (
    tester,
  ) async {
    const text = 'hello اختبار\nsecond line\nlast line';
    final state = await showMenu(
      tester,
      text: text,
      maxLines: 3,
      selection: const TextSelection(
        baseOffset: 2,
        extentOffset: text.length - 2,
      ),
    );
    expectAnchors(tester, state, glyphBounds(state));
    final anchors = menuAnchors(tester);
    expect(
      anchors.secondaryAnchor!.dy,
      greaterThanOrEqualTo(anchors.primaryAnchor.dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('open menu follows scale changes through identity', (
    tester,
  ) async {
    final configs = ValueNotifier(configAt(2));
    addTearDown(configs.dispose);
    final state = await showMenu(tester, configs: configs);
    for (final scale in [1.0, 0.75, 2.0]) {
      configs.value = configAt(scale);
      await tester.pumpAndSettle();
      expectAnchors(tester, state, glyphBounds(state));
      expectVisibleMenu(tester, state, scale);
    }
    expect(tester.state(find.byType(EditableText)), same(state));
  });

  testWidgets('menu after internal scrolling includes text paint offsets', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final state = await showMenu(
      tester,
      scroll: scroll,
      text: 'abcdefghijklmnopqrstuvwxyz0123456789',
      selection: const TextSelection(baseOffset: 10, extentOffset: 14),
    );
    expectAnchors(tester, state, glyphBounds(state));
    scroll.jumpTo(scroll.offset + 16);
    await tester.pump();
    expect(state.showToolbar(), isTrue);
    await tester.pump();
    await tester.pump();
    expectAnchors(tester, state, glyphBounds(state));
  });

  testWidgets('secondary-click position is converted to Overlay coordinates', (
    tester,
  ) async {
    final state = await showMenu(tester);
    final point = state.renderEditable.localToGlobal(const Offset(50, 20));
    await tester.tapAt(
      point,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pump();
    if (find.byType(AdaptiveTextSelectionToolbar).evaluate().isEmpty) {
      expect(state.showToolbar(), isTrue);
    }
    await tester.pump();
    final menu = find.byType(AdaptiveTextSelectionToolbar);
    final overlay =
        Overlay.of(tester.element(menu)).context.findRenderObject()!
            as RenderBox;
    expect(
      (overlay.localToGlobal(menuAnchors(tester).primaryAnchor) - point)
          .distance,
      lessThan(0.001),
    );
    expect(menuAnchors(tester).secondaryAnchor, isNull);
  });

  testWidgets('Cupertino app uses a Flutter menu with corrected anchors', (
    tester,
  ) async {
    final state = await showMenu(
      tester,
      cupertino: true,
      direction: TextDirection.rtl,
      text: 'اختبار',
    );
    expect(find.byType(CupertinoAdaptiveTextSelectionToolbar), findsOneWidget);
    expectAnchors(tester, state, glyphBounds(state));
    expectVisibleMenu(tester, state, 2);
    expect(find.byType(SystemContextMenu), findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('removing the editor removes the portal menu', (tester) async {
    await showMenu(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('menu retains default cut, clipboard and paste actions', (
    tester,
  ) async {
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        switch (call.method) {
          case 'Clipboard.setData':
            clipboard = (call.arguments as Map)['text'] as String;
            return null;
          case 'Clipboard.getData':
            return {'text': clipboard};
          case 'Clipboard.hasStrings':
            return {'value': clipboard?.isNotEmpty ?? false};
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final state = await showMenu(tester);
    await tester.tap(find.text('Cut').first);
    await tester.pump();
    expect(state.textEditingValue.text, 'ho world');
    expect(clipboard, 'ell');
    expect(state.showToolbar(), isTrue);
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Paste').first);
    await tester.pump();
    expect(state.textEditingValue.text, 'hello world');
    expect(tester.takeException(), isNull);
  });
}

void registerSecondaryMenuTrackingTests() {
  group('secondary menu tracking', () {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    setUp(() async {
      if (kIsWeb) {
        binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.contextMenu,
          (_) async => null,
        );
        await BrowserContextMenu.disableContextMenu();
      }
    });
    tearDown(() async {
      ContextMenuController.removeAny();
      if (kIsWeb) {
        await BrowserContextMenu.enableContextMenu();
        binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.contextMenu,
          null,
        );
      }
    });
    for (final setup in [
      (scale: 1.0, adapted: false),
      (scale: 1.0, adapted: true),
      (scale: 1.25, adapted: true),
    ]) {
      for (final nested in [false, true]) {
        testWidgets(
          'right-click tracks parent movement and retargets on reopen '
          'scale=${setup.scale} adapted=${setup.adapted} nested=$nested',
          (tester) async {
            final translation = ValueNotifier(Offset.zero);
            addTearDown(translation.dispose);
            final state = await showMenu(
              tester,
              scale: setup.scale,
              adapted: setup.adapted,
              nestedOverlay: nested,
              wrapContent:
                  (child) => ValueListenableBuilder<Offset>(
                    valueListenable: translation,
                    child: child,
                    builder:
                        (_, offset, child) =>
                            Transform.translate(offset: offset, child: child),
                  ),
            );
            state.hideToolbar();
            await tester.pumpAndSettle();
            const local = Offset(50, 20);
            final click = state.renderEditable.localToGlobal(local);
            await tester.tapAt(
              click,
              kind: PointerDeviceKind.mouse,
              buttons: kSecondaryMouseButton,
            );
            await tester.pumpAndSettle();
            Offset globalAnchor() {
              final menu = find.byType(AdaptiveTextSelectionToolbar);
              final overlay =
                  Overlay.of(tester.element(menu)).context.findRenderObject()!
                      as RenderBox;
              expect(menuAnchors(tester).secondaryAnchor, isNull);
              return overlay.localToGlobal(menuAnchors(tester).primaryAnchor);
            }

            expect((globalAnchor() - click).distance, lessThan(0.001));
            for (final offset in [const Offset(70, 50), const Offset(30, 5)]) {
              translation.value = offset;
              await tester.pump();
              if (passiveFrameScheduler(binding.scheduleFrameCallback) ==
                  null) {
                await tester.pump();
              }
              expect(
                (globalAnchor() - state.renderEditable.localToGlobal(local))
                    .distance,
                lessThan(0.001),
              );
            }
            // A fresh click at the same global position must get a new source
            // offset, rather than retaining the preceding menu's cached offset.
            state.hideToolbar();
            await tester.pumpAndSettle();
            await tester.tapAt(
              click,
              kind: PointerDeviceKind.mouse,
              buttons: kSecondaryMouseButton,
            );
            await tester.pumpAndSettle();
            expect((globalAnchor() - click).distance, lessThan(0.001));
            state.hideToolbar();
            await tester.pumpAndSettle();
            expect(binding.hasScheduledFrame, isFalse);
            expect(tester.takeException(), isNull);
          },
          variant: TargetPlatformVariant({
            TargetPlatform.macOS,
            TargetPlatform.linux,
          }),
        );
      }
    }
  });
}
