// Native geometry regression fixture; uses the production adapter.
// Programmatic composition is not real input-method acceptance.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:screen_size_adapter/screen_size_adapter.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _BaselineApp());
}

class _BaselineApp extends StatefulWidget {
  const _BaselineApp();

  @override
  State<_BaselineApp> createState() => _BaselineState();
}

class _BaselineState extends State<_BaselineApp> {
  static const _channel = MethodChannel('adapter_selection/native');
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _field = GlobalKey();
  final _scroll = ScrollController();
  double _scale = 1;
  double _translation = 0;
  TextDirection _direction = TextDirection.ltr;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _probe());
  }

  EditableTextState get _editable {
    EditableTextState? state;
    void visit(Element element) {
      if (element is StatefulElement && element.state is EditableTextState) {
        state = element.state as EditableTextState;
      }
      element.visitChildElements(visit);
    }

    _field.currentContext!.visitChildElements(visit);
    return state!;
  }

  List<double> _nativeRect(Rect rect) {
    final view = WidgetsBinding.instance.renderViews.single;
    final physical = MatrixUtils.transformRect(
      _editable.renderEditable.getTransformTo(view),
      rect,
    );
    final dpr = view.flutterView.devicePixelRatio;
    return [
      physical.left / dpr,
      physical.top / dpr,
      physical.right / dpr,
      physical.bottom / dpr,
    ];
  }

  bool _matches(dynamic actual, List<double> expected) =>
      actual is List &&
      actual.length == 4 &&
      List.generate(
        4,
        (i) =>
            actual[i] is num &&
            (actual[i] as num).isFinite &&
            ((actual[i] as num) - expected[i]).abs() <= 2,
      ).every((v) => v);

  Future<void> _settle() async {
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    WidgetsBinding.instance.scheduleFrame();
    await WidgetsBinding.instance.endOfFrame;
  }

  Future<bool> _recordGeometry(
    String sample,
    String caseId,
    int glyphIndex, {
    bool atEnd = false,
  }) async {
    final graphemes = sample.characters.toList();
    final starts = <int>[0];
    for (final grapheme in graphemes) {
      starts.add(starts.last + grapheme.length);
    }
    final offset = atEnd ? sample.length : starts[glyphIndex];
    final glyph =
        _editable.renderEditable
            .getBoxesForSelection(
              TextSelection(
                baseOffset: starts[glyphIndex],
                extentOffset: starts[glyphIndex + 1],
              ),
            )
            .first;
    final rtl = glyph.direction == TextDirection.rtl;
    final x =
        atEnd
            ? (rtl ? glyph.left : glyph.right)
            : (rtl ? glyph.right : glyph.left);
    final expected = _nativeRect(Rect.fromLTRB(x, glyph.top, x, glyph.bottom));
    final expectedSelection = _nativeRect(glyph.toRect());
    final composing = _editable.renderEditable.getRectForComposingRange(
      TextRange(start: 0, end: sample.length),
    );
    final snapshot = await _channel.invokeMapMethod<String, dynamic>(
      'snapshot',
      {
        // UIKit position(from:offset:) advances composed characters in
        // this engine. Keep native steps separate from Dart UTF-16.
        'offset': atEnd ? graphemes.length : glyphIndex,
        'selectionStart': glyphIndex,
        'selectionEnd': glyphIndex + 1,
      },
    );
    final actual = snapshot?['queryCaretNativeRect'];
    final selections = snapshot?['selectionNativeRects'];
    final selection =
        selections is List && selections.isNotEmpty
            ? selections.first as Map
            : null;
    final results = <String, bool>{
      'caret':
          snapshot?['queryUtf16Offset'] == offset &&
          actual is List &&
          actual.length == 4 &&
          actual.every((v) => v is num && v.isFinite) &&
          ((actual[0] as num) - expected[0]).abs() <= 2 &&
          ((actual[2] as num) - expected[2]).abs() <= 2,
      'selectionGeometry':
          snapshot?['selectionUtf16Start'] == starts[glyphIndex] &&
          snapshot?['selectionUtf16End'] == starts[glyphIndex + 1] &&
          _matches(selection?['rect'], expectedSelection),
      'selectionDirection':
          (rtl
              ? (selection?['direction']) == 1
              : (selection?['direction']) == 0 ||
                  (selection?['direction']) == -1),
      'composing':
          composing != null &&
          _matches(snapshot?['composingNativeRect'], _nativeRect(composing)),
    };
    final pass = results.values.every((v) => v);
    stdout.writeln(
      'ADAPTER_NATIVE ${jsonEncode({'caseId': caseId, 'backend': 'screenSizeAdapter', 'status': snapshot?['textInputFound'] != true
          ? 'NOT_RUN'
          : pass
          ? 'PASS'
          : 'FAIL', 'sample': sample, 'scale': _scale, 'translation': _translation, 'offset': offset, 'expectedSelectionStart': starts[glyphIndex], 'expectedSelectionEnd': starts[glyphIndex + 1], 'expectedDirection': rtl ? 1 : 0, 'expectedCaret': expected, 'expectedSelection': expectedSelection, 'expectedComposing': composing == null ? null : _nativeRect(composing), 'checks': results, 'snapshot': snapshot, 'driver': 'normal app with current ScreenSizeAdapter; programmatic composing; settled geometry, not real IME'})}',
    );
    return pass;
  }

  Future<void> _probe() async {
    var checks = 0;
    var failures = 0;
    try {
      final samples = ['hello', 'اختبار', '中文🙂 end', 'a👨‍👩‍👧‍👦b'];
      for (var sampleIndex = 0; sampleIndex < samples.length; sampleIndex++) {
        final sample = samples[sampleIndex];
        final graphemes = sample.characters.toList();
        _text.value = TextEditingValue(
          text: sample,
          selection: TextSelection.collapsed(offset: sample.length),
          composing: TextRange(start: 0, end: sample.length),
        );
        _focus.requestFocus();
        for (var step = 0; step < 6; step++) {
          setState(() {
            _direction =
                sampleIndex == 1 ? TextDirection.rtl : TextDirection.ltr;
            _scale = [1.0, 2.0, .75, 1.25, 1.0, 1.0][step];
            _translation = step == 5 ? 35 : 0;
          });
          await _settle();
          for (var position = 0; position < 3; position++) {
            final glyphIndex =
                [0, graphemes.length ~/ 2, graphemes.length - 1][position];
            final pass = await _recordGeometry(
              sample,
              'root-$sampleIndex-$step-$position',
              glyphIndex,
              atEnd: position == 2,
            );
            checks++;
            if (!pass) failures++;
          }
        }
      }
      const longSample =
          '0123456789 abcdefghijklmnopqrstuvwxyz 0123456789 abcdefghijklmnopqrstuvwxyz';
      _text.value = const TextEditingValue(
        text: longSample,
        selection: TextSelection.collapsed(offset: 0),
        composing: TextRange(start: 0, end: longSample.length),
      );
      setState(() {
        _scale = 1;
        _translation = 0;
        _direction = TextDirection.ltr;
      });
      await _settle();
      for (var step = 0; step < 4; step++) {
        _scroll.jumpTo([0.0, 40.0, 80.0, 0.0][step]);
        await _settle();
        final editable = _editable.renderEditable;
        final visible = <int>[];
        for (var index = 0; index < longSample.length; index++) {
          final box =
              editable
                  .getBoxesForSelection(
                    TextSelection(baseOffset: index, extentOffset: index + 1),
                  )
                  .first;
          if (box.left >= 2 && box.right <= editable.size.width - 2) {
            visible.add(index);
          }
        }
        final pass = await _recordGeometry(
          longSample,
          'root-scroll-$step',
          visible[visible.length ~/ 2],
        );
        checks++;
        if (!pass) failures++;
      }
      for (var step = 0; step < 2; step++) {
        _focus.unfocus();
        await _settle();
        _text.value = const TextEditingValue(
          text: 'hello',
          selection: TextSelection.collapsed(offset: 5),
          composing: TextRange(start: 0, end: 5),
        );
        _focus.requestFocus();
        await _settle();
        final pass = await _recordGeometry(
          'hello',
          'root-focus-$step',
          4,
          atEnd: true,
        );
        checks++;
        if (!pass) failures++;
      }
      stdout.writeln(
        'ADAPTER_NATIVE_DONE ${jsonEncode({'checks': checks, 'failures': failures})}',
      );
    } catch (error, stack) {
      stdout.writeln('ADAPTER_NATIVE_ERROR $error\n$stack');
    }
    if (const bool.fromEnvironment('ADAPTER_SELECTION_EXIT')) exit(0);
  }

  @override
  Widget build(BuildContext context) => ScreenSizeAdapter(
    config: ScreenSizeAdapterConfig(
      designSize: MediaQuery.sizeOf(context) / _scale,
      scaleAxis: ScaleAxis.width,
      enableDesktopScaling: true,
    ),
    child: MaterialApp(
      home: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 20, top: 110),
            child: Transform.translate(
              offset: Offset(_translation, 0),
              child: SizedBox(
                width: 180,
                child: TextFormField(
                  key: _field,
                  contextMenuBuilder: ScreenSizeAdapter.contextMenuBuilder,
                  controller: _text,
                  focusNode: _focus,
                  scrollController: _scroll,
                  textDirection: _direction,
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }
}
