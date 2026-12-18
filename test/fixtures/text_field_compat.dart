import 'package:flutter/material.dart';

typedef _FocusPolicyTextFieldFactory =
    TextField Function({
      TextEditingController? controller,
      FocusNode? focusNode,
      TextDirection? textDirection,
      TextStyle? style,
      int? maxLines,
      bool? selectAllOnFocus,
      ScrollController? scrollController,
      EditableTextContextMenuBuilder? contextMenuBuilder,
    });

_FocusPolicyTextFieldFactory? _focusPolicyFactory(Object constructor) =>
    constructor is _FocusPolicyTextFieldFactory ? constructor : null;

final _factory = _focusPolicyFactory(TextField.new);
final supportsSelectAllOnFocus = _factory != null;

// Old SDKs always select all single-line text on desktop/Web focus. Exercise
// that policy there; only the explicit opt-out cases require the newer option.
TextField textFieldWithFocusPolicy({
  TextEditingController? controller,
  FocusNode? focusNode,
  TextDirection? textDirection,
  TextStyle? style,
  int? maxLines = 1,
  bool? selectAllOnFocus,
  ScrollController? scrollController,
  EditableTextContextMenuBuilder? contextMenuBuilder,
}) {
  final factory = _factory;
  if (factory != null) {
    return factory(
      controller: controller,
      focusNode: focusNode,
      textDirection: textDirection,
      style: style,
      maxLines: maxLines,
      selectAllOnFocus: selectAllOnFocus,
      scrollController: scrollController,
      contextMenuBuilder: contextMenuBuilder,
    );
  }
  assert(selectAllOnFocus != false);
  return TextField(
    controller: controller,
    focusNode: focusNode,
    textDirection: textDirection,
    style: style,
    maxLines: maxLines,
    scrollController: scrollController,
    contextMenuBuilder: contextMenuBuilder,
  );
}
