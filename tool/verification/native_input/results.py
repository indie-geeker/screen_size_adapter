"""Evaluate native observations independently of the app's PASS/FAIL labels."""
import json
import math


SAMPLES = ('hello', 'اختبار', '中文🙂 end', 'a👨‍👩‍👧‍👦b')
SCALES = (1, 2, .75, 1.25, 1, 1)
LONG_SAMPLE = '0123456789 abcdefghijklmnopqrstuvwxyz 0123456789 abcdefghijklmnopqrstuvwxyz'
GRAPHEME_STARTS = ((0, 1, 2, 3, 4, 5), (0, 1, 2, 3, 4, 5, 6),
                   (0, 1, 2, 4, 5, 6, 7, 8), (0, 1, 12, 13))


def expected_cases():
    cases = {}
    for sample, text in enumerate(SAMPLES):
        for step, scale in enumerate(SCALES):
            for position in range(3):
                cases[f'root-{sample}-{step}-{position}'] = (
                    text, scale, 35 if step == 5 else 0)
    for step in range(4):
        cases[f'root-scroll-{step}'] = (LONG_SAMPLE, 1, 0)
    for step in range(2):
        cases[f'root-focus-{step}'] = ('hello', 1, 0)
    return cases


def _number(value):
    return type(value) in (int, float) and math.isfinite(value)


def _integer_matches(actual, expected):
    return type(actual) is int and actual == expected


def _rect(value):
    return (isinstance(value, list) and len(value) == 4 and all(map(_number, value)) and
            value[0] <= value[2] and value[1] <= value[3])


def expected_offsets(case):
    if case.startswith('root-focus-'):
        return 5, 4, 5
    if case.startswith('root-scroll-'):
        return None  # Visible glyph varies with SDK font metrics and scroll.
    _, sample, _, position = case.split('-')
    starts = GRAPHEME_STARTS[int(sample)]
    position = int(position)
    glyph = (0, (len(starts) - 1) // 2, len(starts) - 2)[position]
    return (starts[-1] if position == 2 else starts[glyph],
            starts[glyph], starts[glyph + 1])


def _matches(actual, expected, indices=range(4)):
    return (_rect(actual) and _rect(expected) and
            all(abs(actual[i] - expected[i]) <= 2 for i in indices))


def evaluate(log):
    rows, receipts = [], []
    try:
        for line in log.splitlines():
            if 'ADAPTER_NATIVE_ERROR ' in line:
                raise ValueError('Probe reported a framework/native error')
            if 'ADAPTER_NATIVE_DONE ' in line:
                receipts.append(json.loads(line.split('ADAPTER_NATIVE_DONE ', 1)[1]))
            elif 'ADAPTER_NATIVE ' in line:
                rows.append(json.loads(line.split('ADAPTER_NATIVE ', 1)[1]))
        cases = expected_cases()
        if any(not isinstance(row, dict) for row in rows):
            raise ValueError('Invalid native observation object')
        ids = [row['caseId'] for row in rows]
        if len(ids) != len(set(ids)) or set(ids) != set(cases):
            raise ValueError('Missing, duplicated or unexpected native cases')
        if (len(receipts) != 1 or not isinstance(receipts[0], dict) or
                type(receipts[0].get('checks')) is not int or
                receipts[0]['checks'] != len(cases)):
            raise ValueError('Missing or invalid completion receipt')
        results = []
        for row in rows:
            sample, scale, translation = cases[row['caseId']]
            if (row['backend'] != 'screenSizeAdapter' or
                    not _number(row['scale']) or not _number(row['translation']) or
                    (row['sample'], row['scale'], row['translation']) !=
                    (sample, scale, translation)):
                raise ValueError('Observation does not match its matrix case')
            snapshot = row['snapshot']
            if (not isinstance(snapshot, dict) or snapshot.get('textInputFound') is not True or
                    snapshot.get('text') != sample):
                raise ValueError('Missing native input or different native text')
            if not isinstance(snapshot.get('engineBinaryPath'), str) or not snapshot['engineBinaryPath']:
                raise ValueError('Missing native engine identity')
            if (not _rect(row['expectedCaret']) or not _rect(row['expectedSelection']) or
                    not _rect(row['expectedComposing'])):
                raise ValueError('Invalid independently calculated expected geometry')
            offsets = (row['offset'], row['expectedSelectionStart'], row['expectedSelectionEnd'])
            length = len(sample.encode('utf-16-le')) // 2
            expected = expected_offsets(row['caseId'])
            if (any(type(v) is not int for v in offsets) or
                    not (0 <= offsets[0] <= length and 0 <= offsets[1] < offsets[2] <= length) or
                    (expected is not None and offsets != expected) or
                    (expected is None and (offsets[0] != offsets[1] or offsets[2] != offsets[1] + 1)) or
                    type(row['expectedDirection']) is not int or
                    row['expectedDirection'] != (1 if sample == SAMPLES[1] else 0)):
                raise ValueError('Wrong native glyph range, offset or direction')
            rects = snapshot.get('selectionNativeRects')
            selection = rects[0] if isinstance(rects, list) and len(rects) == 1 else {}
            if not isinstance(selection, dict):
                raise ValueError('Invalid native selection object')
            checks = {
                # Glyph boxes do not necessarily have the painted caret's line
                # height in mixed-font runs. Check caret edges, not that height.
                'caretEdges': (_integer_matches(snapshot.get('queryUtf16Offset'), row['offset']) and
                               _matches(snapshot.get('queryCaretNativeRect'),
                                        row['expectedCaret'], (0, 2))),
                'selectionGeometry': (
                    _integer_matches(snapshot.get('selectionUtf16Start'), row['expectedSelectionStart']) and
                    _integer_matches(snapshot.get('selectionUtf16End'), row['expectedSelectionEnd']) and
                    _matches(selection.get('rect'), row['expectedSelection'])),
                # Natural direction is valid for these LTR samples. For RTL,
                # this engine treats Natural as LTR when choosing the caret edge.
                'selectionDirection': (type(selection.get('direction')) is int and
                    selection['direction'] in ((1,) if row['expectedDirection'] == 1 else (-1, 0))),
                'composing': _matches(snapshot.get('composingNativeRect'), row['expectedComposing']),
            }
            results.append({'caseId': row['caseId'], 'checks': checks,
                            'pass': all(checks.values())})
        failed = sum(not row['pass'] for row in results)
        return {'status': 'FAIL' if failed else 'PASS', 'complete': True,
                'observations': len(rows), 'failed': failed, 'results': results}, rows
    except (KeyError, TypeError, ValueError, IndexError) as error:
        return {'status': 'NOT_RUN', 'complete': False, 'error': str(error)}, rows
