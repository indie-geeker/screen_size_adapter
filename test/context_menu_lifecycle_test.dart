import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_size_adapter/screen_size_adapter.dart';

import 'root_viewport_contract_test.dart' show configAt;
import 'root_viewport_test.dart' show nativeView;

class _Editor {
  final controller = TextEditingController(text: 'hello world');
  final focus = FocusNode();
  final changes = ValueNotifier(0);
  final key = GlobalKey<EditableTextState>();
  bool hidden = false;
  bool readOnly = false;
  bool obscure = false;
  bool interactive = true;
  String hiding = 'offstage';
  int overriddenCopies = 0;
  bool overrideCopy = false;
  bool removed = false;
  bool controllerDisposed = false;
  TextEditingController? replacement;
  Matrix4? transform;
  Action<CopySelectionTextIntent>? copyAction;
  Action<PasteTextIntent>? pasteAction;
  List<TextInputFormatter>? formatters;
  ValueChanged<String>? onChanged;
  SelectionChangedCallback? onSelectionChanged;
  bool selectionHandles = true;
  Action<DismissIntent>? dismissAction;
  ActionDispatcher? dispatcher;
  bool fieldDispatcher = false;
  EditableTextState get state => key.currentState!;
  void rebuild() => changes.value++;

  Widget build(double scale) => ScreenSizeAdapter(
    config: configAt(scale),
    child: Actions(
      dispatcher: fieldDispatcher ? null : dispatcher,
      actions: const <Type, Action<Intent>>{},
      child: MaterialApp(
        shortcuts: {
          ...WidgetsApp.defaultShortcuts,
          const SingleActivator(LogicalKeyboardKey.f2):
              CopySelectionTextIntent.copy,
        },
        home: Scaffold(
          body: ValueListenableBuilder<int>(
            valueListenable: changes,
            builder: (_, __, ___) {
              if (removed) return const SizedBox.shrink();
              Widget field = SizedBox(
                width: 240,
                height: 60,
                child: EditableText(
                  key: key,
                  controller: replacement ?? controller,
                  focusNode: focus,
                  style: const TextStyle(fontSize: 16),
                  cursorColor: Colors.blue,
                  backgroundCursorColor: Colors.grey,
                  selectionControls:
                      selectionHandles
                          ? materialTextSelectionHandleControls
                          : null,
                  inputFormatters: formatters,
                  onChanged: onChanged,
                  onSelectionChanged: onSelectionChanged,
                  readOnly: readOnly,
                  obscureText: obscure,
                  enableInteractiveSelection: interactive,
                  contextMenuBuilder: ScreenSizeAdapter.contextMenuBuilder,
                ),
              );
              if (overrideCopy ||
                  copyAction != null ||
                  pasteAction != null ||
                  dismissAction != null ||
                  (fieldDispatcher && dispatcher != null)) {
                field = Actions(
                  dispatcher: fieldDispatcher ? dispatcher : null,
                  actions: {
                    if (copyAction != null)
                      CopySelectionTextIntent: copyAction!
                    else if (overrideCopy)
                      CopySelectionTextIntent:
                          CallbackAction<CopySelectionTextIntent>(
                            onInvoke: (_) {
                              overriddenCopies++;
                              return null;
                            },
                          ),
                    if (pasteAction != null) PasteTextIntent: pasteAction!,
                    if (dismissAction != null) DismissIntent: dismissAction!,
                  },
                  child: field,
                );
              }
              field = switch (hiding) {
                'indexed' => IndexedStack(
                  index: hidden ? 1 : 0,
                  children: [field, const SizedBox(width: 240, height: 60)],
                ),
                'opacity' => Opacity(opacity: hidden ? 0 : 1, child: field),
                'sliver-opacity' || 'sliver-offstage' => CustomScrollView(
                  slivers: [
                    if (hiding == 'sliver-opacity')
                      SliverOpacity(
                        opacity: hidden ? 0 : 1,
                        alwaysIncludeSemantics: true,
                        sliver: SliverToBoxAdapter(child: field),
                      )
                    else
                      SliverOffstage(
                        offstage: hidden,
                        sliver: SliverToBoxAdapter(child: field),
                      ),
                  ],
                ),
                'scale' => Transform.scale(scale: hidden ? 0 : 1, child: field),
                _ => Offstage(offstage: hidden, child: field),
              };
              if (transform != null) {
                field = Transform(transform: transform!, child: field);
              }
              return Padding(padding: const EdgeInsets.all(40), child: field);
            },
          ),
        ),
      ),
    ),
  );

  void dispose() {
    if (!controllerDisposed) controller.dispose();
    focus.dispose();
    changes.dispose();
  }
}

void _semantic(WidgetTester tester, String label, SemanticsAction action) {
  final node = tester.getSemantics(find.text(label).first);
  tester.binding.renderViews.single.owner!.semanticsOwner!.performAction(
    node.id,
    action,
  );
}

Future<bool> _chord(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(
    LogicalKeyboardKey.controlLeft,
    platform: 'linux',
  );
  final handled = await tester.sendKeyEvent(key, platform: 'linux');
  await tester.sendKeyUpEvent(
    LogicalKeyboardKey.controlLeft,
    platform: 'linux',
  );
  await tester.pumpAndSettle();
  return handled;
}

class _NonConsumingCopy extends Action<CopySelectionTextIntent> {
  int calls = 0;

  @override
  bool consumesKey(CopySelectionTextIntent intent) => false;

  @override
  Object? invoke(CopySelectionTextIntent intent) {
    calls++;
    return null;
  }
}

class _DelegatingPaste extends Action<PasteTextIntent> {
  int calls = 0;

  @override
  Object? invoke(PasteTextIntent intent) {
    calls++;
    return callingAction!.invoke(intent);
  }
}

class _DisabledCopy extends Action<CopySelectionTextIntent> {
  int calls = 0;

  @override
  bool isEnabled(CopySelectionTextIntent intent) => false;

  @override
  Object? invoke(CopySelectionTextIntent intent) {
    calls++;
    return null;
  }
}

class _ContextCopy extends ContextAction<CopySelectionTextIntent> {
  final contexts = <BuildContext?>[];

  @override
  Object? invoke(CopySelectionTextIntent intent, [BuildContext? context]) {
    contexts.add(context);
    return 41;
  }
}

class _RecordingDispatcher extends ActionDispatcher {
  _RecordingDispatcher({
    this.preventReentry = false,
    this.decorateResult = false,
  });

  final bool preventReentry;
  final bool decorateResult;
  final calls = <({Action<Intent> action, BuildContext? context})>[];
  int dismissals = 0;
  bool _invoking = false;

  (bool, Object?) _dispatch(
    Action<Intent> action,
    Intent intent,
    BuildContext? context, {
    required bool checkEnabled,
  }) {
    if (intent is DismissIntent) dismissals++;
    if (intent is! CopySelectionTextIntent &&
        intent is! PasteTextIntent &&
        intent is! SelectAllTextIntent) {
      return checkEnabled
          ? super.invokeActionIfEnabled(action, intent, context)
          : (true, super.invokeAction(action, intent, context));
    }
    calls.add((action: action, context: context));
    if (preventReentry && _invoking) return (true, null);
    _invoking = true;
    try {
      final result =
          checkEnabled
              ? super.invokeActionIfEnabled(action, intent, context)
              : (true, super.invokeAction(action, intent, context));
      final value = result.$2;
      return (result.$1, decorateResult && value is int ? value + 1 : value);
    } finally {
      _invoking = false;
    }
  }

  @override
  Object? invokeAction(
    covariant Action<Intent> action,
    covariant Intent intent, [
    BuildContext? context,
  ]) => _dispatch(action, intent, context, checkEnabled: false).$2;

  @override
  (bool, Object?) invokeActionIfEnabled(
    covariant Action<Intent> action,
    covariant Intent intent, [
    BuildContext? context,
  ]) => _dispatch(action, intent, context, checkEnabled: true);
}

class _IfEnabledOnlyDispatcher extends ActionDispatcher {
  _IfEnabledOnlyDispatcher({required this.allowInvocation});

  final bool allowInvocation;
  final contexts = <BuildContext?>[];

  @override
  (bool, Object?) invokeActionIfEnabled(
    covariant Action<Intent> action,
    covariant Intent intent, [
    BuildContext? context,
  ]) {
    if (intent is CopySelectionTextIntent) {
      contexts.add(context);
      if (!allowInvocation) return (false, null);
    }
    return super.invokeActionIfEnabled(action, intent, context);
  }
}

class _InvokeOnlyDispatcher extends ActionDispatcher {
  final contexts = <BuildContext?>[];

  @override
  Object? invokeAction(
    covariant Action<Intent> action,
    covariant Intent intent, [
    BuildContext? context,
  ]) {
    if (intent is! CopySelectionTextIntent) {
      return super.invokeAction(action, intent, context);
    }
    contexts.add(context);
    final result = super.invokeAction(action, intent, context);
    return result is int ? result + 1 : result;
  }
}

void registerContextMenuLifecycleTests() {
  group('menu lifecycle and commands', () {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    String? clipboard;
    int writes = 0;
    int reads = 0;
    Completer<Map<String, Object?>>? pendingClipboard;
    setUp(() async {
      clipboard = 'X';
      writes = 0;
      reads = 0;
      pendingClipboard = null;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          switch (call.method) {
            case 'Clipboard.hasStrings':
              return {'value': clipboard != null};
            case 'Clipboard.getData':
              reads++;
              if (pendingClipboard != null) return pendingClipboard!.future;
              return {'text': clipboard};
            case 'Clipboard.setData':
              writes++;
              clipboard = (call.arguments as Map)['text'] as String;
              return null;
          }
          return null;
        },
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

    Future<_Editor> open(
      WidgetTester tester, {
      double scale = 1.25,
      String hiding = 'offstage',
      bool overrideCopy = false,
      Action<CopySelectionTextIntent>? copyAction,
      Action<PasteTextIntent>? pasteAction,
      List<TextInputFormatter>? formatters,
      ValueChanged<String>? onChanged,
      SelectionChangedCallback? onSelectionChanged,
      bool selectionHandles = true,
      Action<DismissIntent>? dismissAction,
      ActionDispatcher? dispatcher,
      bool fieldDispatcher = false,
    }) async {
      nativeView(tester);
      final e =
          _Editor()
            ..hiding = hiding
            ..overrideCopy = overrideCopy
            ..copyAction = copyAction
            ..pasteAction = pasteAction
            ..formatters = formatters
            ..onChanged = onChanged
            ..onSelectionChanged = onSelectionChanged
            ..selectionHandles = selectionHandles
            ..dismissAction = dismissAction
            ..dispatcher = dispatcher
            ..fieldDispatcher = fieldDispatcher;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        e.dispose();
      });
      await tester.pumpWidget(e.build(scale));
      e.focus.requestFocus();
      await tester.pumpAndSettle();
      e.controller.selection = const TextSelection(
        baseOffset: 1,
        extentOffset: 4,
      );
      await tester.pump();
      expect(e.state.showToolbar(), true);
      await tester.pumpAndSettle();
      return e;
    }

    for (final scale in [0.75, 1.25, 2.0]) {
      for (final collapsed in [false, true]) {
        testWidgets(
          'composing preserves intended paste range scale=$scale collapsed=$collapsed',
          (tester) async {
            final e = await open(tester, scale: scale);
            final wanted =
                collapsed
                    ? const TextSelection.collapsed(offset: 8)
                    : const TextSelection(baseOffset: 6, extentOffset: 9);
            e.controller.value = TextEditingValue(
              text: 'hello world',
              selection: wanted,
              composing: const TextRange(start: 6, end: 11),
            );
            await tester.pumpAndSettle();
            _semantic(tester, 'Paste', SemanticsAction.focus);
            await tester.pumpAndSettle();
            expect(e.controller.selection, wanted);
            // Focus commits composing in the SDK; do not revive the old range.
            expect(e.controller.value.composing, TextRange.empty);
            _semantic(tester, 'Paste', SemanticsAction.tap);
            await tester.pumpAndSettle();
            expect(e.controller.text, collapsed ? 'hello woXrld' : 'hello Xld');
            expect(
              e.controller.selection,
              TextSelection.collapsed(offset: collapsed ? 9 : 7),
            );
            expect(tester.takeException(), isNull);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.macOS),
        );
      }
    }

    for (final hiding in [
      'offstage',
      'indexed',
      'opacity',
      'scale',
      'sliver-opacity',
      'sliver-offstage',
    ]) {
      testWidgets(
        'hiding source disables menu and reopening remains usable: $hiding',
        (tester) async {
          final e = await open(tester, hiding: hiding);
          final saved =
              tester
                  .widget<AdaptiveTextSelectionToolbar>(
                    find.byType(AdaptiveTextSelectionToolbar),
                  )
                  .buttonItems!
                  .firstWhere((item) => item.type == ContextMenuButtonType.copy)
                  .onPressed!;
          e.hidden = true;
          e.rebuild();
          await tester.pump();
          await tester.pump();
          await tester.pumpAndSettle();
          expect(find.text('Copy').hitTestable(), findsNothing);
          saved();
          await tester.pumpAndSettle();
          expect(writes, 0);
          e.hidden = false;
          e.rebuild();
          await tester.pumpAndSettle();
          e.focus.requestFocus();
          await tester.pumpAndSettle();
          // IndexedStack excludes focus on newer SDKs. A real selection event
          // recreates the SDK overlay after focus loss; a raw same-value
          // controller assignment does not do so on Android.
          e.controller.selection = const TextSelection.collapsed(offset: 0);
          e.state.userUpdateTextEditingValue(
            e.controller.value.copyWith(
              selection: const TextSelection(baseOffset: 1, extentOffset: 4),
            ),
            SelectionChangedCause.longPress,
          );
          e.state.showToolbar();
          await tester.pumpAndSettle();
          _semantic(tester, 'Copy', SemanticsAction.tap);
          await tester.pumpAndSettle();
          expect(clipboard, 'ell');
          expect(writes, 1);
          expect(binding.hasScheduledFrame, false);
        },
      );
    }

    for (final mode in ['interactive', 'readonly', 'obscure']) {
      testWidgets(
        'capability changes invalidate visible and captured actions: $mode',
        (tester) async {
          final e = await open(tester);
          final toolbar = tester.widget<AdaptiveTextSelectionToolbar>(
            find.byType(AdaptiveTextSelectionToolbar),
          );
          final saved =
              toolbar.buttonItems!
                  .firstWhere(
                    (item) =>
                        item.type ==
                        (mode == 'readonly'
                            ? ContextMenuButtonType.cut
                            : ContextMenuButtonType.copy),
                  )
                  .onPressed!;
          if (mode == 'interactive') e.interactive = false;
          if (mode == 'readonly') e.readOnly = true;
          if (mode == 'obscure') e.obscure = true;
          e.rebuild();
          await tester.pump();
          await tester.pump();
          await tester.pumpAndSettle();
          expect(find.text('Cut'), findsNothing);
          if (mode != 'readonly') expect(find.text('Copy'), findsNothing);
          if (mode != 'obscure') expect(find.text('Paste'), findsNothing);
          saved();
          await tester.pumpAndSettle();
          expect(writes, 0);
          expect(e.controller.text, 'hello world');
          expect(binding.hasScheduledFrame, false);
        },
      );
    }

    for (final inMenu in [false, true]) {
      testWidgets('Escape closes menu with menu focus=$inMenu', (tester) async {
        final e = await open(tester);
        final selection = e.controller.selection;
        if (inMenu) _semantic(tester, 'Copy', SemanticsAction.focus);
        await tester.pumpAndSettle();
        expect(find.text('Copy').hitTestable(), findsOneWidget);
        expect(
          await tester.sendKeyEvent(
            LogicalKeyboardKey.escape,
            platform: 'linux',
          ),
          true,
        );
        await tester.pumpAndSettle();
        expect(find.text('Copy'), findsNothing);
        expect(e.focus.hasPrimaryFocus, true);
        expect(e.controller.selection, selection);
        expect(binding.hasScheduledFrame, false);
        expect(tester.takeException(), isNull);
      }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
    }

    for (final collapsed in [true, false]) {
      testWidgets(
        'planar paint transform controls menu visibility: $collapsed',
        (tester) async {
          final e = await open(tester);
          final saved =
              tester
                  .widget<AdaptiveTextSelectionToolbar>(
                    find.byType(AdaptiveTextSelectionToolbar),
                  )
                  .buttonItems!
                  .firstWhere((item) => item.type == ContextMenuButtonType.copy)
                  .onPressed!;
          // Zero X collapses the editor. Zero Z leaves an ordinary 2D UI usable.
          e.transform = Matrix4.diagonal3Values(collapsed ? 0 : 1, 1, 0);
          e.rebuild();
          await tester.pump();
          await tester.pump();
          await tester.pumpAndSettle();
          expect(
            find.text('Copy').hitTestable(),
            collapsed ? findsNothing : findsOneWidget,
          );
          saved();
          await tester.pumpAndSettle();
          expect(writes, collapsed ? 0 : 1);
          if (!collapsed) expect(clipboard, 'ell');
          expect(binding.hasScheduledFrame, false);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('Escape closes a handle-free menu before parent dismissal', (
      tester,
    ) async {
      var parentDismissals = 0;
      final e = await open(
        tester,
        selectionHandles: false,
        dismissAction: CallbackAction<DismissIntent>(
          onInvoke: (_) {
            parentDismissals++;
            return null;
          },
        ),
      );
      final selection = e.controller.selection;
      _semantic(tester, 'Copy', SemanticsAction.focus);
      await tester.pumpAndSettle();
      expect(find.text('Copy').hitTestable(), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape, platform: 'linux');
      await tester.pumpAndSettle();
      expect(find.text('Copy'), findsNothing);
      expect(parentDismissals, 0);
      expect(e.focus.hasPrimaryFocus, true);
      expect(e.controller.selection, selection);
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    for (final keyboard in [false, if (!kIsWeb) true]) {
      for (final mutation in [
        'none',
        'dispose',
        'controller',
        'readonly',
        'interactive',
        'hidden',
        'zero-scale',
      ]) {
        testWidgets(
          'pending paste revalidates target: $mutation keyboard=$keyboard',
          (tester) async {
            final changes = <String>[];
            final replacement = TextEditingController(text: 'next document')
              ..selection = const TextSelection(baseOffset: 0, extentOffset: 4);
            addTearDown(replacement.dispose);
            final e = await open(tester, onChanged: changes.add);
            final state = e.state;
            pendingClipboard = Completer<Map<String, Object?>>();
            _semantic(tester, 'Paste', SemanticsAction.focus);
            await tester.pumpAndSettle();
            if (keyboard) {
              await _chord(tester, LogicalKeyboardKey.keyV);
            } else {
              _semantic(tester, 'Paste', SemanticsAction.tap);
              await tester.pumpAndSettle();
            }
            expect(reads, 1);
            switch (mutation) {
              case 'dispose':
                e.removed = true;
              case 'controller':
                e.replacement = replacement;
              case 'readonly':
                e.readOnly = true;
              case 'interactive':
                e.interactive = false;
              case 'hidden':
                e.hidden = true;
              case 'zero-scale':
                e.hiding = 'scale';
                e.hidden = true;
            }
            e.rebuild();
            await tester.pumpAndSettle();
            if (mutation == 'dispose') {
              expect(state.mounted, false);
              e.controller.dispose();
              e.controllerDisposed = true;
            }
            pendingClipboard!.complete({'text': 'X'});
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(
              e.controller.text,
              mutation == 'none' ? 'hXo world' : 'hello world',
            );
            expect(replacement.text, 'next document');
            expect(changes, mutation == 'none' ? ['hXo world'] : isEmpty);
            if (mutation == 'none') {
              expect(
                e.controller.selection,
                const TextSelection.collapsed(offset: 2),
              );
            }
            expect(binding.hasScheduledFrame, false);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.linux),
        );
      }

      testWidgets(
        'paste retains formatters and editing callbacks keyboard=$keyboard',
        (tester) async {
          clipboard = 'x';
          var formats = 0;
          final formattedInputs = <TextEditingValue>[];
          final changes = <String>[];
          TextSelection? selection;
          final e = await open(
            tester,
            formatters: [
              TextInputFormatter.withFunction((before, after) {
                formats++;
                formattedInputs.add(before);
                return after.copyWith(text: after.text.replaceAll('x', 'X'));
              }),
            ],
            onChanged: changes.add,
            onSelectionChanged: (value, _) => selection = value,
          );
          _semantic(tester, 'Paste', SemanticsAction.focus);
          await tester.pumpAndSettle();
          if (keyboard) {
            await _chord(tester, LogicalKeyboardKey.keyV);
          } else {
            _semantic(tester, 'Paste', SemanticsAction.tap);
            await tester.pumpAndSettle();
          }
          expect(reads, 1);
          expect(formats, 1);
          expect(formattedInputs.single.text, 'hello world');
          expect(changes, ['hXo world']);
          expect(e.controller.text, 'hXo world');
          expect(selection, const TextSelection.collapsed(offset: 2));
          expect(e.controller.selection, selection);
          expect(tester.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.linux),
      );
      if (!kIsWeb) {
        testWidgets('menu paste remains undoable keyboard=$keyboard', (
          tester,
        ) async {
          final e = await open(tester);
          await tester.pump(const Duration(milliseconds: 600));
          _semantic(tester, 'Paste', SemanticsAction.focus);
          await tester.pumpAndSettle();
          if (keyboard) {
            await _chord(tester, LogicalKeyboardKey.keyV);
          } else {
            _semantic(tester, 'Paste', SemanticsAction.tap);
            await tester.pumpAndSettle();
          }
          expect(e.controller.text, 'hXo world');
          await tester.pump(const Duration(milliseconds: 600));
          e.focus.requestFocus();
          await tester.pumpAndSettle();
          await _chord(tester, LogicalKeyboardKey.keyZ);
          expect(e.controller.text, 'hello world');
          expect(tester.takeException(), isNull);
        }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
      }
    }

    testWidgets('clipboard failure is reported without changing the editor', (
      tester,
    ) async {
      final e = await open(tester);
      pendingClipboard = Completer<Map<String, Object?>>();
      _semantic(tester, 'Paste', SemanticsAction.tap);
      await tester.pumpAndSettle();
      pendingClipboard!.completeError(
        PlatformException(code: 'clipboard-denied'),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isA<PlatformException>());
      expect(e.controller.text, 'hello world');
      expect(reads, 1);
      expect(tester.takeException(), isNull);
    });

    // A non-platform chord exercises the same command dispatch in VM/Chrome
    // without claiming native browser copy handling.
    for (final fieldDispatcher in [false, true]) {
      for (final inMenu in [false, true]) {
        testWidgets('disabled shortcut still reaches source dispatcher '
            'field=$fieldDispatcher menu=$inMenu', (tester) async {
          final action = _DisabledCopy();
          final dispatcher = _RecordingDispatcher();
          final e = await open(
            tester,
            dispatcher: dispatcher,
            fieldDispatcher: fieldDispatcher,
            copyAction: action,
          );
          if (inMenu) {
            _semantic(tester, 'Copy', SemanticsAction.focus);
          } else {
            e.state.hideToolbar();
          }
          await tester.pumpAndSettle();
          final source = e.focus.context!;
          expect(
            await tester.sendKeyEvent(LogicalKeyboardKey.f2, platform: 'linux'),
            isFalse,
          );
          await tester.pumpAndSettle();
          expect(dispatcher.calls, hasLength(1));
          expect(dispatcher.calls.single.context, same(source));
          expect(
            dispatcher.calls.single.action,
            same(Actions.find<CopySelectionTextIntent>(source)),
          );
          expect(action.calls, 0);
          expect(writes, 0);
          expect(clipboard, 'X');
          expect(e.controller.text, 'hello world');
          expect(tester.takeException(), isNull);
        }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
      }
    }

    // Browser/macOS clipboard shortcuts are forwarded to the native platform.
    // Linux mappings exercise framework dispatch without pretending to test it.
    if (!kIsWeb) {
      for (final fieldDispatcher in [false, true]) {
        testWidgets(
          'Escape retains overlay dispatcher field=$fieldDispatcher',
          (tester) async {
            final dispatcher = _RecordingDispatcher();
            final e = await open(
              tester,
              dispatcher: dispatcher,
              fieldDispatcher: fieldDispatcher,
            );
            final selection = e.controller.selection;
            _semantic(tester, 'Copy', SemanticsAction.focus);
            await tester.pumpAndSettle();
            await tester.sendKeyEvent(
              LogicalKeyboardKey.escape,
              platform: 'linux',
            );
            await tester.pumpAndSettle();
            expect(dispatcher.dismissals, fieldDispatcher ? 0 : 1);
            expect(find.text('Copy'), findsNothing);
            expect(e.focus.hasPrimaryFocus, true);
            expect(e.controller.selection, selection);
            expect(tester.takeException(), isNull);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.linux),
        );
        for (final inMenu in [false, true]) {
          for (final allowInvocation in [false, true]) {
            testWidgets('shortcut retains IfEnabled-only dispatcher '
                'field=$fieldDispatcher menu=$inMenu allow=$allowInvocation', (
              tester,
            ) async {
              final dispatcher = _IfEnabledOnlyDispatcher(
                allowInvocation: allowInvocation,
              );
              final e = await open(
                tester,
                dispatcher: dispatcher,
                fieldDispatcher: fieldDispatcher,
              );
              if (inMenu) {
                _semantic(tester, 'Copy', SemanticsAction.focus);
              } else {
                e.state.hideToolbar();
              }
              await tester.pumpAndSettle();
              expect(
                await _chord(tester, LogicalKeyboardKey.keyC),
                allowInvocation,
              );
              expect(dispatcher.contexts, hasLength(1));
              expect(dispatcher.contexts.single, same(e.focus.context));
              expect(writes, allowInvocation ? 1 : 0);
              expect(clipboard, allowInvocation ? 'ell' : 'X');
              expect(tester.takeException(), isNull);
            }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
          }
          testWidgets('public invocation retains Invoke-only dispatcher '
              'field=$fieldDispatcher menu=$inMenu', (tester) async {
            final dispatcher = _InvokeOnlyDispatcher();
            final action = _ContextCopy();
            final e = await open(
              tester,
              dispatcher: dispatcher,
              fieldDispatcher: fieldDispatcher,
              copyAction: action,
            );
            if (inMenu) {
              _semantic(tester, 'Copy', SemanticsAction.focus);
            } else {
              e.state.hideToolbar();
            }
            await tester.pumpAndSettle();
            await _chord(tester, LogicalKeyboardKey.keyC);
            // ShortcutManager does not enter the invokeAction override.
            expect(dispatcher.contexts, isEmpty);
            final result = Actions.invoke<CopySelectionTextIntent>(
              FocusManager.instance.primaryFocus!.context!,
              CopySelectionTextIntent.copy,
            );
            expect(result, 42);
            expect(dispatcher.contexts, hasLength(1));
            expect(dispatcher.contexts.single, same(e.focus.context));
            expect(action.contexts, hasLength(2));
            for (final context in action.contexts) {
              expect(context, same(e.focus.context));
            }
            expect(tester.takeException(), isNull);
          }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
          for (final preventReentry in [false, true]) {
            for (final key in [
              LogicalKeyboardKey.keyC,
              LogicalKeyboardKey.keyA,
              LogicalKeyboardKey.keyV,
            ]) {
              testWidgets('editing dispatches once field=$fieldDispatcher '
                  'menu=$inMenu guard=$preventReentry key=$key', (
                tester,
              ) async {
                final dispatcher = _RecordingDispatcher(
                  preventReentry: preventReentry,
                );
                final e = await open(
                  tester,
                  dispatcher: dispatcher,
                  fieldDispatcher: fieldDispatcher,
                );
                final sourceContext = e.focus.context!;
                if (inMenu) {
                  _semantic(tester, 'Copy', SemanticsAction.focus);
                } else {
                  e.state.hideToolbar();
                }
                await tester.pumpAndSettle();
                await _chord(tester, key);
                expect(dispatcher.calls, hasLength(1));
                expect(dispatcher.calls.single.context, same(sourceContext));
                if (key == LogicalKeyboardKey.keyC) {
                  expect(clipboard, 'ell');
                  expect(writes, 1);
                  expect(
                    dispatcher.calls.single.action,
                    same(Actions.find<CopySelectionTextIntent>(sourceContext)),
                  );
                } else if (key == LogicalKeyboardKey.keyA) {
                  expect(
                    e.controller.selection,
                    const TextSelection(baseOffset: 0, extentOffset: 11),
                  );
                } else {
                  expect(e.controller.text, 'hXo world');
                  expect(reads, 1);
                }
                expect(tester.takeException(), isNull);
              }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
            }
          }
          testWidgets(
            'dispatch preserves context and result field=$fieldDispatcher '
            'menu=$inMenu',
            (tester) async {
              final dispatcher = _RecordingDispatcher(decorateResult: true);
              final action = _ContextCopy();
              final e = await open(
                tester,
                dispatcher: dispatcher,
                fieldDispatcher: fieldDispatcher,
                copyAction: action,
              );
              final sourceContext = e.focus.context!;
              if (inMenu) {
                _semantic(tester, 'Copy', SemanticsAction.focus);
              } else {
                e.state.hideToolbar();
              }
              await tester.pumpAndSettle();
              final result = Actions.invoke<CopySelectionTextIntent>(
                FocusManager.instance.primaryFocus!.context!,
                CopySelectionTextIntent.copy,
              );
              expect(result, 42);
              expect(dispatcher.calls, hasLength(1));
              expect(dispatcher.calls.single.context, same(sourceContext));
              expect(action.contexts, hasLength(1));
              expect(action.contexts.single, same(sourceContext));
              expect(writes, 0);
            },
            variant: TargetPlatformVariant.only(TargetPlatform.linux),
          );
        }
        testWidgets(
          'menu resolves replaced dispatcher field=$fieldDispatcher',
          (tester) async {
            final previous = _RecordingDispatcher();
            final current = _RecordingDispatcher(preventReentry: true);
            final e = await open(
              tester,
              dispatcher: previous,
              fieldDispatcher: fieldDispatcher,
            );
            _semantic(tester, 'Copy', SemanticsAction.focus);
            await tester.pumpAndSettle();
            e.dispatcher = current;
            await tester.pumpWidget(e.build(1.25));
            await tester.pumpAndSettle();
            expect(find.text('Copy').hitTestable(), findsOneWidget);
            await _chord(tester, LogicalKeyboardKey.keyC);
            expect(previous.calls, isEmpty);
            expect(current.calls, hasLength(1));
            expect(current.calls.single.context, same(e.focus.context));
            expect(clipboard, 'ell');
            expect(writes, 1);
            expect(tester.takeException(), isNull);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.linux),
        );
      }
      for (final inMenu in [false, true]) {
        testWidgets(
          'non-consuming application action with menu focus=$inMenu',
          (tester) async {
            final action = _NonConsumingCopy();
            final e = await open(tester, copyAction: action);
            if (inMenu) {
              _semantic(tester, 'Copy', SemanticsAction.focus);
            } else {
              e.state.hideToolbar();
            }
            await tester.pumpAndSettle();
            expect(await _chord(tester, LogicalKeyboardKey.keyC), false);
            expect(action.calls, 1);
            expect(writes, 0);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.linux),
        );
      }
      testWidgets(
        'application paste override delegates to the guarded default',
        (tester) async {
          final action = _DelegatingPaste();
          final e = await open(tester, pasteAction: action);
          pendingClipboard = Completer<Map<String, Object?>>();
          _semantic(tester, 'Paste', SemanticsAction.focus);
          await tester.pumpAndSettle();
          await _chord(tester, LogicalKeyboardKey.keyV);
          expect(action.calls, 1);
          expect(reads, 1);
          e.removed = true;
          e.rebuild();
          await tester.pumpAndSettle();
          e.controller.dispose();
          e.controllerDisposed = true;
          pendingClipboard!.complete({'text': 'X'});
          await tester.pumpAndSettle();
          expect(e.controller.text, 'hello world');
          expect(tester.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.linux),
      );
      for (final inMenu in [false, true]) {
        for (final key in [
          LogicalKeyboardKey.keyC,
          LogicalKeyboardKey.keyX,
          LogicalKeyboardKey.keyA,
          LogicalKeyboardKey.keyV,
        ]) {
          testWidgets('editing shortcut $key with menu focus=$inMenu', (
            tester,
          ) async {
            final e = await open(tester);
            if (inMenu) {
              _semantic(tester, 'Copy', SemanticsAction.focus);
            } else {
              e.state.hideToolbar();
            }
            await tester.pumpAndSettle();
            await _chord(tester, key);
            if (key == LogicalKeyboardKey.keyC) {
              expect(clipboard, 'ell');
              expect(writes, 1);
            }
            if (key == LogicalKeyboardKey.keyX) {
              expect(e.controller.text, 'ho world');
              expect(clipboard, 'ell');
            }
            if (key == LogicalKeyboardKey.keyA) {
              expect(
                e.controller.selection,
                const TextSelection(baseOffset: 0, extentOffset: 11),
              );
            }
            if (key == LogicalKeyboardKey.keyV) {
              expect(e.controller.text, 'hXo world');
            }
          }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
        }
      }
      testWidgets('menu shortcuts honor application action overrides', (
        tester,
      ) async {
        final e = await open(tester, overrideCopy: true);
        _semantic(tester, 'Copy', SemanticsAction.focus);
        await tester.pumpAndSettle();
        await _chord(tester, LogicalKeyboardKey.keyC);
        expect(e.overriddenCopies, 1);
        expect(writes, 0);
      }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
    }
  });
}

void main() => registerContextMenuLifecycleTests();
