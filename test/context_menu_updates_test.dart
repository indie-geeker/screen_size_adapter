import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_size_adapter/screen_size_adapter.dart';

import 'context_menu_test.dart' show expectAnchors, glyphBounds;
import 'root_viewport_contract_test.dart' show configAt;
import 'root_viewport_test.dart' show nativeView;

Future<EditableTextState> _showRawMenu(
  WidgetTester tester, {
  required ValueNotifier<double> fontSize,
  required TextSelection selection,
  double scale = 1.25,
  SelectionChangedCallback? onSelectionChanged,
  ValueNotifier<Matrix4>? fieldTransform,
  ValueNotifier<Matrix4>? overlayTransform,
}) async {
  nativeView(tester);
  final controller = TextEditingController(text: 'hello world');
  final focus = FocusNode();
  addTearDown(controller.dispose);
  addTearDown(focus.dispose);
  addTearDown(ContextMenuController.removeAny);
  Widget field = SizedBox(
    width: 240,
    height: 60,
    child: ValueListenableBuilder<double>(
      valueListenable: fontSize,
      builder:
          (_, size, __) => EditableText(
            controller: controller,
            focusNode: focus,
            style: TextStyle(fontSize: size),
            cursorColor: Colors.blue,
            backgroundCursorColor: Colors.grey,
            contextMenuBuilder: ScreenSizeAdapter.contextMenuBuilder,
            onSelectionChanged: onSelectionChanged,
          ),
    ),
  );
  if (fieldTransform != null) {
    field = ValueListenableBuilder<Matrix4>(
      valueListenable: fieldTransform,
      child: field,
      builder: (_, matrix, child) => Transform(transform: matrix, child: child),
    );
  }
  Widget app = MaterialApp(
    home: Scaffold(
      body: Padding(padding: const EdgeInsets.all(80), child: field),
    ),
  );
  if (overlayTransform != null) {
    app = ValueListenableBuilder<Matrix4>(
      valueListenable: overlayTransform,
      child: app,
      builder: (_, matrix, child) => Transform(transform: matrix, child: child),
    );
  }
  await tester.pumpWidget(
    ScreenSizeAdapter(config: configAt(scale), child: app),
  );
  focus.requestFocus();
  await tester.pumpAndSettle();
  controller.selection = selection;
  await tester.pump();
  final state = tester.state<EditableTextState>(find.byType(EditableText));
  expect(state.showToolbar(), isTrue);
  await tester.pumpAndSettle();
  return state;
}

void _focusMenuButton(WidgetTester tester, {required bool collapsed}) {
  final button = tester.getSemantics(
    find.text(collapsed ? 'Paste' : 'Copy').first,
  );
  tester.binding.renderViews.single.owner!.semanticsOwner!.performAction(
    button.id,
    SemanticsAction.focus,
  );
}

// Reuse the same behavior assertions in the VM suite and the Chrome entry point.
void registerContextMenuUpdateTests() {
  group('open menu updates', () {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    setUp(() async {
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async =>
            call.method == 'Clipboard.hasStrings' ? {'value': true} : null,
      );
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
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
      if (kIsWeb) {
        await BrowserContextMenu.enableContextMenu();
        binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.contextMenu,
          null,
        );
      }
    });

    for (final collapsed in [false, true]) {
      testWidgets(
        'non-finite projected anchors close the menu (collapsed=$collapsed)',
        (tester) async {
          final font = ValueNotifier(16.0);
          final transform = ValueNotifier(Matrix4.identity());
          addTearDown(font.dispose);
          addTearDown(transform.dispose);
          final selection =
              collapsed
                  ? const TextSelection.collapsed(offset: 4)
                  : const TextSelection(baseOffset: 1, extentOffset: 4);
          final state = await _showRawMenu(
            tester,
            fontSize: font,
            selection: selection,
            fieldTransform: transform,
          );
          var clipboardActions = 0;
          binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            (call) async {
              if (call.method == 'Clipboard.setData' ||
                  call.method == 'Clipboard.getData') {
                clipboardActions++;
              }
              return call.method == 'Clipboard.hasStrings'
                  ? {'value': true}
                  : null;
            },
          );
          final saved =
              tester
                  .widget<AdaptiveTextSelectionToolbar>(
                    find.byType(AdaptiveTextSelectionToolbar),
                  )
                  .buttonItems!
                  .firstWhere(
                    (item) =>
                        item.type ==
                        (collapsed
                            ? ContextMenuButtonType.paste
                            : ContextMenuButtonType.copy),
                  )
                  .onPressed!;
          final rect =
              collapsed
                  ? state.renderEditable.getLocalRectForCaret(
                    const TextPosition(offset: 4),
                  )
                  : glyphBounds(state);
          // The matrix remains finite and invertible, but this selected edge
          // projects onto w=0. The caret exercises the collapsed fallback too.
          transform.value = Matrix4.identity()..setEntry(3, 0, -1 / rect.left);
          await tester.pump();
          saved();
          await tester.pump();
          await tester.pumpAndSettle();
          expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
          expect(clipboardActions, 0);
          expect(state.textEditingValue.selection, selection);
          expect(state.textEditingValue.text, 'hello world');
          expect(binding.hasScheduledFrame, isFalse);
          expect(binding.transientCallbackCount, 0);
          expect(tester.takeException(), isNull);

          transform.value = Matrix4.identity();
          await tester.pumpAndSettle();
          expect(state.showToolbar(), isTrue);
          await tester.pumpAndSettle();
          expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }

    for (final zeroZ in [false, true]) {
      testWidgets('finite projected anchors remain usable (zeroZ=$zeroZ)', (
        tester,
      ) async {
        final font = ValueNotifier(16.0);
        final transform = ValueNotifier(Matrix4.identity());
        addTearDown(font.dispose);
        addTearDown(transform.dispose);
        final state = await _showRawMenu(
          tester,
          fontSize: font,
          selection: const TextSelection(baseOffset: 1, extentOffset: 4),
          fieldTransform: transform,
        );
        String? copied;
        binding.defaultBinaryMessenger.setMockMethodCallHandler(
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
        transform.value =
            zeroZ
                ? Matrix4.diagonal3Values(1, 1, 0)
                : (Matrix4.identity()..setEntry(3, 0, 1 / 256));
        await tester.pump();
        await tester.pump();
        await tester.pumpAndSettle();
        expectAnchors(tester, state, glyphBounds(state));
        final menu = tester.widget<AdaptiveTextSelectionToolbar>(
          find.byType(AdaptiveTextSelectionToolbar),
        );
        expect(menu.anchors.primaryAnchor.isFinite, isTrue);
        expect(menu.anchors.secondaryAnchor!.isFinite, isTrue);
        expect(find.text('Copy').hitTestable(), findsOneWidget);
        final copy = tester.getSemantics(find.text('Copy').first);
        tester.binding.renderViews.single.owner!.semanticsOwner!.performAction(
          copy.id,
          SemanticsAction.tap,
        );
        await tester.pumpAndSettle();
        expect(copied, 'ell');
        expect(binding.hasScheduledFrame, isFalse);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('non-finite secondary-click conversion closes the menu', (
      tester,
    ) async {
      final font = ValueNotifier(16.0);
      final transform = ValueNotifier(Matrix4.identity());
      addTearDown(font.dispose);
      addTearDown(transform.dispose);
      final state = await _showRawMenu(
        tester,
        fontSize: font,
        selection: const TextSelection(baseOffset: 1, extentOffset: 4),
        scale: 1,
        overlayTransform: transform,
      );
      final point = state.renderEditable.localToGlobal(const Offset(48, 20));
      expect(point.dx, 128);
      state.hideToolbar();
      await tester.pumpAndSettle();
      state.renderEditable.handleSecondaryTapDown(
        TapDownDetails(globalPosition: point),
      );
      expect(state.showToolbar(), isTrue);
      await tester.pumpAndSettle();
      final menu = tester.widget<AdaptiveTextSelectionToolbar>(
        find.byType(AdaptiveTextSelectionToolbar),
      );
      expect(menu.anchors.primaryAnchor, point);
      expect(menu.anchors.secondaryAnchor, isNull);
      var writes = 0;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') writes++;
          return call.method == 'Clipboard.hasStrings' ? {'value': true} : null;
        },
      );
      final saved =
          menu.buttonItems!
              .firstWhere((item) => item.type == ContextMenuButtonType.copy)
              .onPressed!;
      // The source and Overlay move together. A valid forward projection must
      // follow the source, rather than treating the original global tap as a
      // fixed point on the inverse projection's horizon.
      transform.value = Matrix4.identity()..setEntry(3, 0, 1 / point.dx);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AdaptiveTextSelectionToolbar>(
              find.byType(AdaptiveTextSelectionToolbar),
            )
            .anchors
            .primaryAnchor,
        point,
      );
      // Projecting that original source hit onto the forward horizon is still
      // invalid. Even a previously captured callback must reject it.
      transform.value = Matrix4.identity()..setEntry(3, 0, -1 / point.dx);
      await tester.pump();
      saved();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
      expect(writes, 0);
      expect(binding.hasScheduledFrame, isFalse);
      expect(binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    });

    for (final perspective in [false, true]) {
      for (final custom in [if (!perspective) false, true]) {
        testWidgets('secondary click preserves planar Overlay coordinates '
            '(perspective=$perspective custom=$custom)', (tester) async {
          nativeView(tester);
          final controller = TextEditingController(text: 'hello world');
          final focus = FocusNode();
          addTearDown(controller.dispose);
          addTearDown(focus.dispose);
          addTearDown(ContextMenuController.removeAny);
          await tester.pumpWidget(
            Transform(
              transform:
                  perspective
                      ? (Matrix4.identity()..setEntry(3, 0, 1 / 256))
                      : Matrix4.diagonal3Values(1, 1, 0),
              child: MaterialApp(
                home: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.all(80),
                    child: SizedBox(
                      width: 240,
                      child: TextField(
                        controller: controller,
                        focusNode: focus,
                        contextMenuBuilder:
                            custom
                                ? ScreenSizeAdapter.contextMenuBuilder
                                : (_, state) =>
                                    AdaptiveTextSelectionToolbar.editableText(
                                      editableTextState: state,
                                    ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          focus.requestFocus();
          await tester.pumpAndSettle();
          controller.selection = const TextSelection(
            baseOffset: 1,
            extentOffset: 4,
          );
          await tester.pumpAndSettle();
          final state = tester.state<EditableTextState>(
            find.byType(EditableText),
          );
          final point = state.renderEditable.localToGlobal(
            const Offset(48, 20),
          );
          await tester.tapAt(
            point,
            kind: PointerDeviceKind.mouse,
            buttons: kSecondaryMouseButton,
          );
          await tester.pumpAndSettle();
          expect(state.renderEditable.lastSecondaryTapDownPosition, point);
          final menu = tester.widget<AdaptiveTextSelectionToolbar>(
            find.byType(AdaptiveTextSelectionToolbar),
          );
          // TextField's editor starts at (80, 92); the transform surrounds
          // the Overlay too, so its local anchor remains (128, 112).
          expect(
            (menu.anchors.primaryAnchor - const Offset(128, 112)).distance,
            lessThan(0.000001),
          );
          expect(menu.anchors.secondaryAnchor, isNull);
          expect(binding.hasScheduledFrame, isFalse);
          expect(tester.takeException(), isNull);
        }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
      }
    }

    for (final collapsed in [false, true]) {
      final selection =
          collapsed
              ? const TextSelection.collapsed(offset: 4)
              : const TextSelection(baseOffset: 1, extentOffset: 4);
      for (final scale in [0.75, 1.25, 2.0]) {
        testWidgets('fixed-box font changes update anchors at $scale '
            '(collapsed=$collapsed)', (tester) async {
          final font = ValueNotifier(16.0);
          addTearDown(font.dispose);
          final state = await _showRawMenu(
            tester,
            fontSize: font,
            selection: selection,
            scale: scale,
          );
          final size = state.renderEditable.size;
          Rect bounds() =>
              collapsed
                  ? state.renderEditable.getLocalRectForCaret(
                    const TextPosition(offset: 4),
                  )
                  : glyphBounds(state);
          for (final nextSize in [24.0, 12.0, 16.0]) {
            final before = bounds();
            font.value = nextSize;
            await tester.pump();
            // Old SDKs detect paint changes after the first frame. Require
            // correct anchors by the next frame instead of merely settling.
            await tester.pump();
            expect(state.renderEditable.size, size);
            expect(bounds(), isNot(before));
            expectAnchors(tester, state, bounds());
            expect(state.textEditingValue.selection, selection);
          }
          await tester.pumpAndSettle();
          expect(binding.hasScheduledFrame, isFalse);
          state.hideToolbar();
          await tester.pumpAndSettle();
          expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
          expect(binding.transientCallbackCount, 0);
          await tester.pump(const Duration(milliseconds: 100));
          expect(binding.hasScheduledFrame, isFalse);
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets(
        'selection callback stays current on menu focus, return and close '
        '(collapsed=$collapsed)',
        (tester) async {
          final font = ValueNotifier(16.0);
          addTearDown(font.dispose);
          TextSelection? reported;
          final state = await _showRawMenu(
            tester,
            fontSize: font,
            selection: selection,
            onSelectionChanged: (selection, _) => reported = selection,
          );
          reported = null;
          _focusMenuButton(tester, collapsed: collapsed);
          await tester.pumpAndSettle();
          expect(state.widget.focusNode.hasPrimaryFocus, isFalse);
          expect(state.textEditingValue.selection, selection);
          expect(reported, selection);

          reported = null;
          state.widget.focusNode.requestFocus();
          await tester.pumpAndSettle();
          expect(state.widget.focusNode.hasPrimaryFocus, isTrue);
          expect(state.textEditingValue.selection, selection);
          expect(reported, selection);

          _focusMenuButton(tester, collapsed: collapsed);
          await tester.pumpAndSettle();
          reported = null;
          state.hideToolbar();
          await tester.pumpAndSettle();
          expect(state.widget.focusNode.hasPrimaryFocus, isTrue);
          expect(state.textEditingValue.selection, selection);
          expect(reported, selection);
          expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
          expect(tester.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );
    }

    testWidgets(
      'application can update selection during the restoration callback',
      (tester) async {
        const original = TextSelection(baseOffset: 1, extentOffset: 4);
        const chosenByApp = TextSelection(baseOffset: 6, extentOffset: 11);
        final font = ValueNotifier(16.0);
        addTearDown(font.dispose);
        late EditableTextState state;
        var armed = false;
        var replacements = 0;
        TextSelection? reported;
        state = await _showRawMenu(
          tester,
          fontSize: font,
          selection: original,
          onSelectionChanged: (selection, _) {
            reported = selection;
            if (armed && selection == original) {
              armed = false;
              replacements++;
              state.userUpdateTextEditingValue(
                state.textEditingValue.copyWith(selection: chosenByApp),
                SelectionChangedCause.keyboard,
              );
            }
          },
        );
        armed = true;
        _focusMenuButton(tester, collapsed: false);
        await tester.pumpAndSettle();
        expect(replacements, 1);
        expect(state.textEditingValue.selection, chosenByApp);
        expect(reported, chosenByApp);
        expect(state.textEditingValue.text, 'hello world');
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  });
}

void main() => registerContextMenuUpdateTests();
