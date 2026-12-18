import 'dart:async';

import 'package:flutter/cupertino.dart'
    show CupertinoAdaptiveTextSelectionToolbar;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show Clipboard;

// New SDKs provide this setting as an instance member.
// ignore: unused_import
import 'editable_text_compat.dart';
import 'frame_callback_compat.dart';

Widget buildSelectionContextMenu(
  BuildContext context,
  EditableTextState state,
) => _SelectionContextMenu(state: state);

bool _sourceIsVisible(EditableTextState state) {
  if (!state.mounted) return false;
  final render = state.renderEditable;
  RenderObject child = render;
  if (!child.attached) return false;
  if (!render.hasSize) return false;
  for (
    RenderObject? parent = child.parent;
    parent != null;
    parent = child.parent
  ) {
    // Reparenting can attach a new transform before its first layout.
    if (parent is RenderBox && !parent.hasSize) return false;
    if (!parent.paintsChild(child)) return false;
    // SliverOpacity/SliverOffstage on the minimum SDK do not report all
    // suppressed painting through paintsChild. Geometry also covers slivers
    // outside the viewport; opacity uses the same rounded alpha as painting.
    if (parent is RenderSliver && parent.geometry?.visible != true) {
      return false;
    }
    // Read offstage directly too: its old geometry can still be present when
    // the independent portal is laid out before the sliver in this frame.
    if (parent is RenderSliverOffstage && parent.offstage) return false;
    if (parent is RenderSliverOpacity && (parent.opacity * 255).round() == 0) {
      return false;
    }
    // Older SDKs do not implement paintsChild for IndexedStack.
    if (parent is RenderIndexedStack) {
      RenderBox? displayed = parent.firstChild;
      for (var i = 0; i < (parent.index ?? 0); i++) {
        if (displayed == null) break;
        displayed = parent.childAfter(displayed);
      }
      if (parent.index == null || displayed != child) return false;
    }
    child = parent;
  }
  final transform = render.getTransformTo(null);
  if (transform.storage.any((value) => !value.isFinite)) return false;
  // Match Flutter's planar hit-test transform. A collapsed paint transform
  // cannot anchor an actionable portal, but a zero Z scale still paints 2D UI.
  final inverse = PointerEvent.removePerspectiveTransform(transform);
  final determinant = inverse.invert();
  if (!determinant.isFinite ||
      determinant == 0 ||
      inverse.storage.any((value) => !value.isFinite)) {
    return false;
  }
  return true;
}

bool _sourceAllowsActions(EditableTextState state) =>
    state.mounted && state.widget.selectionEnabled && _sourceIsVisible(state);

Future<void> _pasteText(
  EditableTextState editor,
  SelectionChangedCause cause,
) async {
  bool canPaste() =>
      _sourceAllowsActions(editor) &&
      !editor.widget.readOnly &&
      editor.textEditingValue.selection.isValid;
  if (!canPaste()) return;
  final controller = editor.widget.controller;
  try {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    // Clipboard access can wait for a browser permission prompt. The original
    // editor/controller must still own the operation when its result arrives.
    if (data?.text == null ||
        !editor.mounted ||
        editor.widget.controller != controller ||
        !canPaste()) {
      return;
    }
    final value = editor.textEditingValue;
    final selection = value.selection;
    final collapsed = value.copyWith(
      selection: TextSelection.collapsed(offset: selection.end),
    );
    // Keep formatters, onChanged, selection notifications and undo handling in
    // EditableText, following its default paste replacement/caret semantics.
    editor.userUpdateTextEditingValue(
      collapsed.replaced(selection, data!.text!),
      cause,
    );
    if (cause == SelectionChangedCause.toolbar &&
        editor.mounted &&
        editor.widget.controller == controller) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (editor.mounted &&
            editor.widget.controller == controller &&
            canPaste()) {
          editor.bringIntoView(editor.textEditingValue.selection.extent);
        }
      });
      editor.hideToolbar();
    }
  } catch (error, stack) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'screen_size_adapter',
        context: ErrorDescription('while pasting text into the menu editor'),
      ),
    );
  }
}

// Focus ancestry alone does not carry the editor's Actions widget into Overlay.
// Resolve at invocation time so controller changes and app action overrides
// retain exactly the same dispatch context as the focused editor.
class _EditorAction<T extends Intent> extends ContextAction<T> {
  _EditorAction(this.editor, {this.action});

  final EditableTextState editor;
  final Action<T>? action;
  Action<T>? _invokedAction;

  Action<T>? _findAction(T intent) {
    if (!editor.mounted) return null;
    final target = editor.widget.focusNode.context;
    return target == null
        ? null
        : action ?? Actions.maybeFind<T>(target, intent: intent);
  }

  @override
  bool isEnabled(T intent, [BuildContext? context]) {
    if (!_sourceAllowsActions(editor)) return false;
    final target = editor.widget.focusNode.context;
    if (target == null) return false;
    final action = _findAction(intent);
    return action is ContextAction<T>
        ? action.isEnabled(intent, target)
        : action?.isEnabled(intent) ?? false;
  }

  @override
  Object? invoke(T intent, [BuildContext? context]) {
    if (!isEnabled(intent)) return null;
    final target = editor.widget.focusNode.context!;
    _invokedAction = _findAction(intent)!;
    return Actions.of(target).invokeAction(_invokedAction!, intent, target);
  }

  (bool, Object?) _invokeIfEnabled(T intent) {
    // Shortcuts use this entry independently of invokeAction. Applications may
    // override only one dispatcher method, so preserve the caller's entry.
    // The source dispatcher owns the Action's enabled check, including any
    // application feedback for disabled commands. Only guard source validity
    // here, otherwise menu focus silently skips that dispatcher entry.
    if (!_sourceAllowsActions(editor)) return (false, null);
    final target = editor.widget.focusNode.context;
    if (target == null) return (false, null);
    _invokedAction = _findAction(intent);
    if (_invokedAction == null) return (false, null);
    return Actions.of(
      target,
    ).invokeActionIfEnabled(_invokedAction!, intent, target);
  }

  @override
  bool consumesKey(T intent) =>
      (_invokedAction ?? _findAction(intent))?.consumesKey(intent) ?? false;

  @override
  KeyEventResult toKeyEventResult(T intent, Object? invokeResult) {
    final action = _invokedAction ?? _findAction(intent);
    _invokedAction = null;
    return action?.toKeyEventResult(intent, invokeResult) ??
        KeyEventResult.ignored;
  }
}

// A forwarded command must enter the editor's application dispatcher only once.
// The menu can inherit a different dispatcher from its Overlay, so let the
// bridge resolve the editor's current dispatcher instead of intercepting the
// bridge itself. Keep ordinary menu commands on their original dispatch path.
class _MenuActionDispatcher extends ActionDispatcher {
  const _MenuActionDispatcher(this.fallback);

  final ActionDispatcher fallback;

  @override
  Object? invokeAction(
    covariant Action<Intent> action,
    covariant Intent intent, [
    BuildContext? context,
  ]) =>
      action is _EditorAction<Intent>
          ? super.invokeAction(action, intent, context)
          : fallback.invokeAction(action, intent, context);

  @override
  (bool, Object?) invokeActionIfEnabled(
    covariant Action<Intent> action,
    covariant Intent intent, [
    BuildContext? context,
  ]) =>
      action is _EditorAction<Intent>
          ? action._invokeIfEnabled(intent)
          : fallback.invokeActionIfEnabled(action, intent, context);
}

class _SelectionContextMenu extends StatefulWidget {
  const _SelectionContextMenu({required this.state});

  final EditableTextState state;

  @override
  State<_SelectionContextMenu> createState() => _SelectionContextMenuState();
}

class _SelectionContextMenuState extends State<_SelectionContextMenu> {
  final _portal = OverlayPortalController()..show();
  final _menuFocus = FocusNode(canRequestFocus: false);
  final _focusManager = FocusManager.instance;
  late EditableTextState _editor;
  late TextEditingController _controller;
  late TextEditingValue _lastValue;
  FocusNode? _previousPrimaryFocus;
  bool _previousFocusWasInMenu = false;
  bool _handledFocusSelection = false;
  bool _closing = false;
  int _revision = 0;
  ({TextEditingValue before, TextEditingValue after, int revision})?
  _pendingRestore;

  @override
  void initState() {
    super.initState();
    _editor = widget.state;
    _controller = _editor.widget.controller;
    _lastValue = _controller.value;
    _controller.addListener(_handleEditingChanged);
    _rememberPrimaryFocus();
    _focusManager.addListener(_rememberPrimaryFocus);
  }

  void _rememberPrimaryFocus() {
    // FocusManager notifies after every node listener has run. Keeping the
    // previous focus here makes detection independent of node listener order.
    _previousPrimaryFocus = _focusManager.primaryFocus;
    _previousFocusWasInMenu = !_closing && _menuFocus.hasFocus;
    _handledFocusSelection = false;
  }

  bool get _isMenuFocusTransition {
    final current = _focusManager.primaryFocus;
    if (current == _previousPrimaryFocus) return false;
    final editorFocus = _editor.widget.focusNode;
    return (_previousPrimaryFocus == editorFocus &&
            !_closing &&
            _menuFocus.hasFocus) ||
        (_previousFocusWasInMenu && current == editorFocus);
  }

  void _handleEditingChanged() {
    final before = _lastValue;
    final after = _controller.value;
    _lastValue = after;
    _revision++;
    if (!_editor.mounted ||
        _controller != _editor.widget.controller ||
        !_editor.widget.selectAllOnFocus ||
        !_editor.widget.selectionEnabled ||
        _editor.widget.maxLines != 1 ||
        !before.selection.isValid ||
        _handledFocusSelection ||
        !_isMenuFocusTransition) {
      return;
    }
    final selectAll = TextSelection(
      baseOffset: 0,
      extentOffset: before.text.length,
    );
    final composingAfterSelectAll =
        before.composing.start == 0 &&
                before.composing.end == before.text.length
            ? before.composing
            : TextRange.empty;
    if (before.selection == selectAll ||
        (after != before.copyWith(selection: selectAll) &&
            after !=
                before.copyWith(
                  selection: selectAll,
                  composing: composingAfterSelectAll,
                ))) {
      return;
    }
    // Only undo the focus-triggered select-all. Every subsequent controller
    // notification invalidates this revision, including application updates
    // that return to exactly the same value before the microtask runs.
    _handledFocusSelection = true;
    _pendingRestore = (
      before: after.copyWith(selection: before.selection),
      after: after,
      revision: _revision,
    );
    scheduleMicrotask(_restorePendingSelection);
  }

  void _restorePendingSelection() {
    final pending = _pendingRestore;
    _pendingRestore = null;
    if (pending == null ||
        !_editor.mounted ||
        _controller != _editor.widget.controller ||
        pending.revision != _revision ||
        _controller.value != pending.after) {
      return;
    }
    if (_editor.widget.focusNode.hasPrimaryFocus ||
        (!_closing && _menuFocus.hasFocus)) {
      // Keep EditableText's selection callbacks in sync with the correction.
      // A direct controller write leaves consumers observing the SDK's earlier
      // select-all notification. Selection-only updates do not run formatters.
      _editor.userUpdateTextEditingValue(pending.before, null);
    }
  }

  bool _syncEditor() {
    if (_editor == widget.state &&
        _controller == widget.state.widget.controller) {
      return false;
    }
    _controller.removeListener(_handleEditingChanged);
    _editor = widget.state;
    _controller = _editor.widget.controller;
    _lastValue = _controller.value;
    _pendingRestore = null;
    _revision++;
    _controller.addListener(_handleEditingChanged);
    _rememberPrimaryFocus();
    return true;
  }

  @override
  void dispose() {
    _closing = true;
    _menuFocus.dispose();
    // Detaching a focused menu schedules focus restoration. Observe that final
    // focus transaction too, then release both listeners in the same microtask
    // turn. The editor's mounted/controller guards also cover its removal.
    scheduleMicrotask(() {
      _restorePendingSelection();
      _controller.removeListener(_handleEditingChanged);
      _focusManager.removeListener(_rememberPrimaryFocus);
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.state.mounted) return const SizedBox.shrink();
    _syncEditor();
    // EditableText wraps builders in a follower with a native-coordinate offset.
    // Render the menu directly in its Overlay to avoid that extra translation.
    // The portal shares the SDK menu's lifetime and inherited configuration.
    final opacity =
        context.findAncestorWidgetOfExactType<FadeTransition>()?.opacity ??
        kAlwaysCompleteAnimation;
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder:
          (context) => Positioned.fill(
            child: TapRegion(
              groupId: SelectableRegion,
              child: TextFieldTapRegion(
                groupId: widget.state.widget.groupId,
                child: FadeTransition(
                  opacity: opacity,
                  // Semantic focus can precede the tap by a frame. Keep menu
                  // buttons in the editor's focus tree so EditableText does not
                  // dispose the toolbar before that tap reaches the button.
                  child: Focus(
                    focusNode: _menuFocus,
                    parentNode: widget.state.widget.focusNode,
                    child: Actions(
                      dispatcher: _MenuActionDispatcher(Actions.of(context)),
                      actions: {
                        CopySelectionTextIntent:
                            _EditorAction<CopySelectionTextIntent>(
                              widget.state,
                            ),
                        PasteTextIntent: _EditorAction<PasteTextIntent>(
                          widget.state,
                          action: Action<PasteTextIntent>.overridable(
                            context: widget.state.context,
                            defaultAction: CallbackAction<PasteTextIntent>(
                              onInvoke:
                                  (intent) =>
                                      _pasteText(widget.state, intent.cause),
                            ),
                          ),
                        ),
                        SelectAllTextIntent: _EditorAction<SelectAllTextIntent>(
                          widget.state,
                        ),
                        // The portal is visible even when a raw EditableText
                        // without selection handles reports no SDK toolbar.
                        DismissIntent: CallbackAction<DismissIntent>(
                          onInvoke: (_) {
                            if (widget.state.mounted) {
                              widget.state.hideToolbar(
                                widget.state.widget.selectionControls
                                    is! TextSelectionHandleControls,
                              );
                            }
                            return null;
                          },
                        ),
                      },
                      child: _SelectionToolbar(
                        state: widget.state,
                        syncEditor: _syncEditor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      child: const SizedBox.shrink(),
    );
  }
}

class _SelectionToolbar extends StatefulWidget {
  const _SelectionToolbar({required this.state, required this.syncEditor});

  final EditableTextState state;
  final bool Function() syncEditor;

  @override
  State<_SelectionToolbar> createState() => _SelectionToolbarState();
}

class _SelectionToolbarState extends State<_SelectionToolbar> {
  final _schedulePassiveFrame = passiveFrameScheduler(
    WidgetsBinding.instance.scheduleFrameCallback,
  );
  int? _geometryFrame;
  int _postFrameEpoch = 0;
  bool _postFramePending = false;
  RenderBox? _overlay;
  List<double>? _layoutGeometry;
  ({bool visible, bool selection, bool readOnly, bool obscure})?
  _layoutCapabilities;
  bool _dismissPending = false;
  Offset? _secondaryTap;
  Offset? _secondaryTapLocal;

  ({bool visible, bool selection, bool readOnly, bool obscure})
  _capabilities() => (
    visible: _sourceIsVisible(state),
    selection: state.widget.selectionEnabled,
    readOnly: state.widget.readOnly,
    obscure: state.widget.obscureText,
  );

  void _dismiss({bool requireValidAnchors = false}) {
    if (_dismissPending) return;
    _dismissPending = true;
    scheduleMicrotask(() {
      if (!mounted || !state.mounted) return;
      // A newly attached ancestor may finish layout later in the same frame.
      // Recheck before closing; refresh once if only geometry was unavailable.
      final overlay = _overlay;
      final sourceAllowsActions = _sourceAllowsActions(state);
      final anchorsAreValid =
          !requireValidAnchors ||
          (sourceAllowsActions &&
              overlay != null &&
              overlay.attached &&
              overlay.hasSize &&
              _readAnchors(overlay) != null);
      if (sourceAllowsActions && anchorsAreValid) {
        _dismissPending = false;
        setState(() {});
      } else {
        state.hideToolbar();
      }
    });
  }

  void _invoke(ContextMenuButtonItem item) {
    if (!mounted) return;
    final overlay = _overlay;
    if (!_sourceAllowsActions(state) ||
        overlay == null ||
        !overlay.attached ||
        !overlay.hasSize ||
        _readAnchors(overlay) == null) {
      _dismiss(requireValidAnchors: true);
      return;
    }
    // The editor may have rebuilt since this button was painted. Do not run a
    // stale capability or a callback captured before a controller replacement.
    for (final current in state.contextMenuButtonItems) {
      if (current.type == item.type && current.label == item.label) {
        if (current.onPressed != null) {
          if (current.type == ContextMenuButtonType.paste) {
            _pasteText(state, SelectionChangedCause.toolbar);
          } else {
            current.onPressed!();
          }
        }
        return;
      }
    }
  }

  EditableTextState get state => widget.state;

  @override
  void initState() {
    super.initState();
    _scheduleGeometryUpdate();
  }

  void _scheduleGeometryUpdate() {
    // Ancestor scrolls and paint transforms do not notify RenderEditable's
    // own scroll offset. Refresh during frames already requested by the app,
    // before layout, so the menu follows in that same frame and stays clamped
    // to the Overlay. Do not drive an animation while the menu is stationary.
    if (_geometryFrame != null || _postFramePending) return;
    final schedule = _schedulePassiveFrame;
    if (schedule != null) {
      _geometryFrame = schedule((_) {
        _geometryFrame = null;
        setState(() {});
        _scheduleGeometryUpdate();
      }, scheduleNewFrame: false);
      return;
    }
    // Old SDKs cannot register a passive callback before layout. Observe paint
    // instead and request one correction frame only when geometry changed.
    // This may lag movement by one frame, but never drives idle animations.
    final epoch = _postFrameEpoch;
    _postFramePending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (epoch != _postFrameEpoch) return;
      _postFramePending = false;
      if (!mounted || !state.mounted) return;
      final editorChanged = widget.syncEditor();
      if (editorChanged ||
          _layoutCapabilities != _capabilities() ||
          !listEquals(_layoutGeometry, _readGeometry())) {
        setState(() {});
      }
      _scheduleGeometryUpdate();
    });
  }

  List<double>? _readGeometry({TextSelectionToolbarAnchors? anchors}) {
    final render = state.renderEditable;
    final overlay = _overlay;
    if (!render.attached ||
        !render.hasSize ||
        overlay == null ||
        !overlay.attached ||
        !overlay.hasSize) {
      return null;
    }
    anchors ??= _readAnchors(overlay);
    if (anchors == null) return null;
    final secondary = anchors.secondaryAnchor;
    return [
      ...render.getTransformTo(overlay).storage,
      render.size.width,
      render.size.height,
      overlay.size.width,
      overlay.size.height,
      // A local style update can move glyphs without resizing the editor or
      // changing its transform. Compare the exact anchors used for placement.
      anchors.primaryAnchor.dx,
      anchors.primaryAnchor.dy,
      if (secondary != null) ...[secondary.dx, secondary.dy],
    ];
  }

  TextSelectionToolbarAnchors? _readAnchors(RenderBox overlay) {
    final render = state.renderEditable;
    final secondaryTap = render.lastSecondaryTapDownPosition;
    if (secondaryTap != null) {
      if (_secondaryTap != secondaryTap || _secondaryTapLocal == null) {
        final sourceInverse = PointerEvent.removePerspectiveTransform(
          render.getTransformTo(null),
        );
        final determinant = sourceInverse.invert();
        if (!determinant.isFinite ||
            determinant == 0 ||
            sourceInverse.storage.any((value) => !value.isFinite)) {
          return null;
        }
        final local = MatrixUtils.transformPoint(sourceInverse, secondaryTap);
        if (!local.isFinite) return null;
        _secondaryTap = secondaryTap;
        _secondaryTapLocal = local;
      }
      // Keep the original hit relative to its editor for this menu lifetime.
      // Ancestor paint movement must move right-click menus just like menus
      // anchored to glyphs. A newly opened menu captures its own hit again.
      final currentTap = MatrixUtils.transformPoint(
        render.getTransformTo(null),
        _secondaryTapLocal!,
      );
      if (!currentTap.isFinite) return null;
      // Invert the Overlay's projected XY plane, as Flutter hit testing does.
      // A zero Z scale leaves that plane usable even though globalToLocal's
      // full 4D inverse would return Offset.zero. Keep XY perspective terms so
      // inverse-horizon points remain non-finite and are rejected below.
      final inverse = PointerEvent.removePerspectiveTransform(
        overlay.getTransformTo(null),
      );
      final determinant = inverse.invert();
      if (!determinant.isFinite ||
          determinant == 0 ||
          inverse.storage.any((value) => !value.isFinite)) {
        return null;
      }
      final anchor = MatrixUtils.transformPoint(inverse, currentTap);
      return anchor.isFinite
          ? TextSelectionToolbarAnchors(primaryAnchor: anchor)
          : null;
    }
    final value = state.textEditingValue;
    final selection = value.selection;
    final selectedRect =
        selection.isValid ? render.getRectForComposingRange(selection) : null;
    final rect =
        selectedRect ??
        render.getLocalRectForCaret(
          TextPosition(
            offset: selection.extentOffset.clamp(0, value.text.length),
            affinity: selection.affinity,
          ),
        );
    // The range API includes text paint/scroll offsets and normalized glyph
    // boxes, unlike direction-dependent selection endpoints.
    final visibleRect = Rect.fromLTRB(
      rect.left.clamp(0, render.size.width),
      rect.top.clamp(0, render.size.height),
      rect.right.clamp(0, render.size.width),
      rect.bottom.clamp(0, render.size.height),
    );
    final bounds = MatrixUtils.transformRect(
      render.getTransformTo(overlay),
      visibleRect,
    );
    // A finite, invertible perspective matrix can still project a selected
    // edge onto the horizon. Never pass non-finite geometry into the toolbar
    // or its semantics, including overflow when computing the anchor centers.
    if (!bounds.isFinite ||
        !bounds.topCenter.isFinite ||
        !bounds.bottomCenter.isFinite) {
      return null;
    }
    return TextSelectionToolbarAnchors(
      primaryAnchor: bounds.topCenter,
      secondaryAnchor: bounds.bottomCenter,
    );
  }

  void _cancelGeometryUpdate() {
    // Post-frame callbacks cannot be removed on older SDKs. Invalidate the
    // closure so deactivation/disposal cannot keep it or its successor alive.
    _postFrameEpoch++;
    _postFramePending = false;
    final callback = _geometryFrame;
    if (callback != null) {
      WidgetsBinding.instance.cancelFrameCallbackWithId(callback);
      _geometryFrame = null;
    }
  }

  @override
  void deactivate() {
    _cancelGeometryUpdate();
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _scheduleGeometryUpdate();
  }

  @override
  void dispose() {
    _cancelGeometryUpdate();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!state.mounted) return const SizedBox.shrink();
    // Scale, keyboard and window changes may alter the Overlay transform even
    // when the selected text has not changed.
    MediaQuery.of(context);
    final render = state.renderEditable;
    return AnimatedBuilder(
      animation: Listenable.merge([
        state.widget.controller,
        render.offset,
        state.clipboardStatus,
      ]),
      builder:
          (context, _) => LayoutBuilder(
            // Resolve geometry during layout, after the editable field has laid
            // out. This also avoids stale text bounds during window resizing.
            builder: (context, _) {
              if (!state.mounted || !render.attached) {
                return const SizedBox.shrink();
              }
              // A same-value controller replacement need not rebuild the SDK
              // menu entry. Synchronize after the editor widget has rebuilt;
              // overlay widgets can build before the deeper editor subtree.
              widget.syncEditor();
              _layoutCapabilities = _capabilities();
              if (!_layoutCapabilities!.visible ||
                  !_layoutCapabilities!.selection) {
                _dismiss();
                return const SizedBox.shrink();
              }
              final overlay =
                  Overlay.of(context).context.findRenderObject()! as RenderBox;
              _overlay = overlay;
              final anchors = _readAnchors(overlay);
              if (anchors == null) {
                _layoutGeometry = null;
                _dismiss(requireValidAnchors: true);
                return const SizedBox.shrink();
              }
              _layoutGeometry = _readGeometry(anchors: anchors);
              final items = [
                for (final item in state.contextMenuButtonItems)
                  ContextMenuButtonItem(
                    type: item.type,
                    label: item.label,
                    onPressed:
                        item.onPressed == null ? null : () => _invoke(item),
                  ),
              ];
              if (Localizations.of<MaterialLocalizations>(
                    context,
                    MaterialLocalizations,
                  ) ==
                  null) {
                return CupertinoAdaptiveTextSelectionToolbar.buttonItems(
                  anchors: anchors,
                  buttonItems: items,
                );
              }
              return AdaptiveTextSelectionToolbar.buttonItems(
                anchors: anchors,
                buttonItems: items,
              );
            },
          ),
    );
  }
}
