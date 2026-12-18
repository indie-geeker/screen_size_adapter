@TestOn('browser')
library;

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_size_adapter/screen_size_adapter.dart';

import 'context_menu_test.dart'
    as menu_tests
    show showMenu, registerSecondaryMenuTrackingTests;
import 'context_menu_lifecycle_test.dart'
    show registerContextMenuLifecycleTests;
import 'context_menu_updates_test.dart' show registerContextMenuUpdateTests;
import 'fixtures/text_field_compat.dart' show supportsSelectAllOnFocus;
import 'fixtures/web_context_menu.dart' as web_example;
import 'fixtures/web_context_menu_restore.dart' as web_restore_example;

void main() {
  menu_tests.registerSecondaryMenuTrackingTests();
  registerContextMenuUpdateTests();
  registerContextMenuLifecycleTests();
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    // Widget tests have no engine context-menu channel. Acknowledge that
    // boundary explicitly; the SDK's Web gating and menu widget are real.
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.contextMenu,
      (call) async {
        calls.add(call);
        return null;
      },
    );
  });

  tearDown(() async {
    ContextMenuController.removeAny();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.contextMenu,
      (_) async => null,
    );
    await BrowserContextMenu.enableContextMenu();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.contextMenu,
      null,
    );
  });

  for (final selectAll in [false, true]) {
    for (final returning in [false, true]) {
      testWidgets(
        'Web copies the application selection in the same focus transaction '
        '(selectAll=$selectAll, returning=$returning)',
        (tester) async {
          await BrowserContextMenu.disableContextMenu();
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
          addTearDown(
            () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
              SystemChannels.platform,
              null,
            ),
          );
          final state = await menu_tests.showMenu(
            tester,
            selectAllOnFocus: selectAll,
          );
          void focusCopy() {
            final button = tester.getSemantics(find.text('Copy').first);
            binding.renderViews.single.owner!.semanticsOwner!.performAction(
              button.id,
              SemanticsAction.focus,
            );
          }

          if (returning) {
            focusCopy();
            await tester.pumpAndSettle();
          }
          const chosenByApp = TextSelection(baseOffset: 6, extentOffset: 11);
          state.widget.controller.selection = chosenByApp;
          if (returning) {
            state.widget.focusNode.requestFocus();
          } else {
            focusCopy();
          }
          await tester.pumpAndSettle();
          expect(state.textEditingValue.selection, chosenByApp);
          final copy = tester.getSemantics(find.text('Copy').first);
          binding.renderViews.single.owner!.semanticsOwner!.performAction(
            copy.id,
            SemanticsAction.tap,
          );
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
    'README runtime restore closes the open menu before enabling browser menus',
    (tester) async {
      await web_example.main();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'hello world');
      final state = tester.state<EditableTextState>(find.byType(EditableText));
      const selection = TextSelection(baseOffset: 1, extentOffset: 4);
      state.widget.controller.selection = selection;
      await tester.pump();
      expect(state.showToolbar(), isTrue);
      await tester.pumpAndSettle();
      final copy = tester.getSemantics(find.text('Copy').first);
      binding.renderViews.single.owner!.semanticsOwner!.performAction(
        copy.id,
        SemanticsAction.focus,
      );
      await tester.pumpAndSettle();

      final acknowledged = Completer<void>();
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.contextMenu,
        (call) async {
          calls.add(call);
          if (call.method == 'enableContextMenu') await acknowledged.future;
          return null;
        },
      );
      final restore = web_restore_example.restoreBrowserContextMenu();
      await tester.pumpAndSettle();
      expect(calls.last.method, 'enableContextMenu');
      expect(BrowserContextMenu.enabled, isFalse);
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
      expect(state.textEditingValue.selection, selection);
      expect(binding.transientCallbackCount, 0);
      acknowledged.complete();
      await restore;
      expect(BrowserContextMenu.enabled, isTrue);
      expect(state.showToolbar(), isFalse);

      await web_restore_example.restoreFlutterContextMenu();
      expect(state.showToolbar(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final stock in [false, true]) {
    testWidgets('runtime menu policy supports repeated secondary gestures '
        '(stock=$stock; framework/channel boundary)', (tester) async {
      expect(binding.semanticsEnabled, isTrue);
      await web_restore_example.restoreFlutterContextMenu();
      final controller = TextEditingController(text: 'hello world');
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      });
      var builds = 0;
      Widget builder(BuildContext context, EditableTextState state) {
        builds++;
        return stock
            ? AdaptiveTextSelectionToolbar.editableText(
              editableTextState: state,
            )
            : ScreenSizeAdapter.contextMenuBuilder(context, state);
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(80),
              child: TextField(
                controller: controller,
                focusNode: focus,
                contextMenuBuilder: builder,
              ),
            ),
          ),
        ),
      );
      focus.requestFocus();
      await tester.pumpAndSettle();
      final state = tester.state<EditableTextState>(find.byType(EditableText));
      final point = state.renderEditable.localToGlobal(const Offset(40, 10));
      Future<void> rightClick() async {
        await tester.tapAt(
          point,
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await tester.pumpAndSettle();
      }

      for (var cycle = 0; cycle < 3; cycle++) {
        await rightClick();
        expect(find.text('Copy').hitTestable(), findsOneWidget);
        await web_restore_example.restoreBrowserContextMenu();
        await tester.pumpAndSettle();
        final beforeNative = builds;
        await rightClick();
        expect(BrowserContextMenu.enabled, isTrue);
        expect(find.text('Copy'), findsNothing);
        expect(builds, beforeNative);
        await web_restore_example.restoreFlutterContextMenu();
        await rightClick();
        expect(BrowserContextMenu.enabled, isFalse);
        expect(builds, greaterThan(beforeNative));
        expect(find.text('Copy').hitTestable(), findsOneWidget);
        state.hideToolbar();
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  }

  testWidgets(
    'default browser menu prevents the Flutter builder from running',
    (tester) async {
      var builderCalls = 0;
      await tester.pumpWidget(
        ScreenSizeAdapter(
          config: const ScreenSizeAdapterConfig(designSize: Size(375, 812)),
          child: MaterialApp(
            home: Scaffold(
              body: TextField(
                contextMenuBuilder: (context, state) {
                  builderCalls++;
                  return ScreenSizeAdapter.contextMenuBuilder(context, state);
                },
              ),
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'hello world');
      final state = tester.state<EditableTextState>(find.byType(EditableText));
      state.widget.controller.selection = const TextSelection(
        baseOffset: 1,
        extentOffset: 4,
      );
      await tester.pump();
      expect(BrowserContextMenu.enabled, isTrue);
      expect(state.showToolbar(), isFalse);
      await tester.pumpAndSettle();
      expect(builderCalls, 0);
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
      expect(
        calls,
        isEmpty,
        reason: 'The adapter must not change browser policy',
      );
    },
  );

  testWidgets('README startup awaits Web opt-in before showing Flutter menus', (
    tester,
  ) async {
    final acknowledged = Completer<void>();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.contextMenu,
      (call) async {
        calls.add(call);
        await acknowledged.future;
        return null;
      },
    );
    final startup = web_example.main();
    await tester.pump();
    expect(calls.single.method, 'disableContextMenu');
    expect(BrowserContextMenu.enabled, isTrue);
    expect(find.byType(ScreenSizeAdapter), findsNothing);

    acknowledged.complete();
    await startup;
    await tester.pump();
    expect(BrowserContextMenu.enabled, isFalse);
    await tester.enterText(find.byType(TextField), 'hello world');
    final state = tester.state<EditableTextState>(find.byType(EditableText));
    state.widget.controller.selection = const TextSelection(
      baseOffset: 1,
      extentOffset: 4,
    );
    await tester.pump();
    expect(state.showToolbar(), isTrue);
    await tester.pumpAndSettle();
    final menu = find.byType(AdaptiveTextSelectionToolbar);
    expect(menu, findsOneWidget);
    final overlay =
        Overlay.of(tester.element(menu)).context.findRenderObject()!
            as RenderBox;
    final glyphs = state.renderEditable
        .getBoxesForSelection(state.textEditingValue.selection)
        .map((box) => box.toRect())
        .reduce((a, b) => a.expandToInclude(b));
    final native = MatrixUtils.transformRect(
      state.renderEditable.getTransformTo(null),
      glyphs,
    );
    final anchors = tester.widget<AdaptiveTextSelectionToolbar>(menu).anchors;
    expect(
      (overlay.localToGlobal(anchors.primaryAnchor) - native.topCenter)
          .distance,
      lessThan(0.001),
    );
    expect(tester.takeException(), isNull);
  });

  for (final scale in [0.75, 1.25, 2.0]) {
    for (final collapsed in [false, true]) {
      testWidgets(
        'Web Shift+Tab returns menu focus without selecting all at $scale '
        '(collapsed=$collapsed)',
        (tester) async {
          await BrowserContextMenu.disableContextMenu();
          final controller = TextEditingController(text: 'hello world');
          final focus = FocusNode();
          addTearDown(controller.dispose);
          addTearDown(focus.dispose);
          binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            (call) async =>
                call.method == 'Clipboard.hasStrings' ? {'value': true} : null,
          );
          addTearDown(
            () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
              SystemChannels.platform,
              null,
            ),
          );
          await tester.pumpWidget(
            ScreenSizeAdapter(
              config: ScreenSizeAdapterConfig(
                designSize: const Size(800, 600),
                minScale: scale,
                maxScale: scale,
                enableDesktopScaling: true,
              ),
              child: MaterialApp(
                theme: ThemeData(platform: TargetPlatform.macOS),
                home: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.all(80),
                    child: TextField(
                      controller: controller,
                      focusNode: focus,
                      contextMenuBuilder: ScreenSizeAdapter.contextMenuBuilder,
                    ),
                  ),
                ),
              ),
            ),
          );
          focus.requestFocus();
          await tester.pumpAndSettle();
          final selection =
              collapsed
                  ? const TextSelection.collapsed(offset: 4)
                  : const TextSelection(baseOffset: 1, extentOffset: 4);
          controller.selection = selection;
          await tester.pump();
          final state = tester.state<EditableTextState>(
            find.byType(EditableText),
          );
          expect(state.showToolbar(), isTrue);
          await tester.pumpAndSettle();
          final button = tester.getSemantics(
            find.text(collapsed ? 'Paste' : 'Cut').first,
          );
          binding.renderViews.single.owner!.semanticsOwner!.performAction(
            button.id,
            SemanticsAction.focus,
          );
          await tester.pumpAndSettle();
          expect(focus.hasPrimaryFocus, isFalse);
          expect(controller.selection, selection);
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          await tester.pumpAndSettle();
          expect(focus.hasPrimaryFocus, isTrue);
          expect(controller.selection, selection);
          // Web delegates Backspace to the browser's native editing session.
          // A synthetic Flutter key event cannot perform that DOM edit; check
          // its selection here and exercise deletion in browser acceptance.
          expect(controller.text, 'hello world');
          expect(tester.takeException(), isNull);
        },
      );
    }

    for (final replaceSelection in [false, true]) {
      testWidgets('Web semantic focus then paste preserves selection at $scale '
          '(replace=$replaceSelection)', (tester) async {
        await BrowserContextMenu.disableContextMenu();
        final controller = TextEditingController(text: 'before after');
        final focus = FocusNode();
        addTearDown(controller.dispose);
        addTearDown(focus.dispose);
        var reads = 0;
        // Clipboard permission/contents belong to browser acceptance. Mock
        // that boundary while exercising real semantic focus, a settled
        // frame, and the default toolbar action through the public builder.
        binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.getData') {
              reads++;
              return {'text': '中文 😀'};
            }
            if (call.method == 'Clipboard.hasStrings') {
              return {'value': true};
            }
            return null;
          },
        );
        addTearDown(
          () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await tester.pumpWidget(
          ScreenSizeAdapter(
            config: ScreenSizeAdapterConfig(
              designSize: const Size(800, 600),
              minScale: scale,
              maxScale: scale,
              enableDesktopScaling: true,
            ),
            child: MaterialApp(
              theme: ThemeData(platform: TargetPlatform.macOS),
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(80),
                  child: TextField(
                    controller: controller,
                    focusNode: focus,
                    contextMenuBuilder: ScreenSizeAdapter.contextMenuBuilder,
                  ),
                ),
              ),
            ),
          ),
        );
        focus.requestFocus();
        await tester.pumpAndSettle();
        final selection = TextSelection(
          baseOffset: replaceSelection ? 0 : 7,
          extentOffset: 7,
        );
        controller.selection = selection;
        await tester.pump();
        final state = tester.state<EditableTextState>(
          find.byType(EditableText),
        );
        expect(state.showToolbar(), isTrue);
        await tester.pumpAndSettle();
        final paste = tester.getSemantics(find.text('Paste').first);
        expect(
          paste.getSemanticsData().hasAction(SemanticsAction.focus),
          isTrue,
        );
        binding.renderViews.single.owner!.semanticsOwner!.performAction(
          paste.id,
          SemanticsAction.focus,
        );
        await tester.pumpAndSettle();
        expect(focus.hasFocus, isTrue);
        expect(focus.hasPrimaryFocus, isFalse);
        expect(controller.selection, selection);
        expect(find.text('Paste'), findsOneWidget);
        binding.renderViews.single.owner!.semanticsOwner!.performAction(
          paste.id,
          SemanticsAction.tap,
        );
        await tester.pumpAndSettle();
        expect(reads, 1);
        expect(
          controller.text,
          replaceSelection ? '中文 😀after' : 'before 中文 😀after',
        );
        expect(
          controller.selection,
          TextSelection.collapsed(
            offset: (replaceSelection ? 0 : 7) + '中文 😀'.length,
          ),
        );
        expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
        expect(BrowserContextMenu.enabled, isFalse);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
