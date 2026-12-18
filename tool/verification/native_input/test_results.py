import copy
import json
import unittest

from results import evaluate, expected_cases, expected_offsets


def observations():
    rows = []
    for case, (text, scale, translation) in expected_cases().items():
        direction = 1 if text == 'اختبار' else 0
        offset, start, end = expected_offsets(case) or (0, 0, 1)
        snapshot = {
            'textInputFound': True, 'text': text, 'engineBinaryPath': '/test/Flutter',
            'queryUtf16Offset': offset, 'queryCaretNativeRect': [10, 20, 10, 40],
            'selectionUtf16Start': start, 'selectionUtf16End': end,
            'selectionNativeRects': [{'rect': [10, 20, 30, 40], 'direction': direction}],
            'composingNativeRect': [10, 20, 50, 40],
        }
        rows.append({
            'caseId': case, 'backend': 'screenSizeAdapter', 'sample': text,
            'scale': scale, 'translation': translation, 'offset': offset,
            'expectedSelectionStart': start, 'expectedSelectionEnd': end,
            'expectedDirection': direction, 'expectedCaret': [10, 20, 10, 40],
            'expectedSelection': [10, 20, 30, 40],
            'expectedComposing': [10, 20, 50, 40], 'snapshot': snapshot,
            'status': 'PASS', 'checks': {'untrustedAppLabel': True},
        })
    return rows


def log(rows, receipt=True):
    lines = ['flutter: ADAPTER_NATIVE ' + json.dumps(row) for row in rows]
    if receipt:
        lines.append('flutter: ADAPTER_NATIVE_DONE {"checks": 78}')
    return '\n'.join(lines)


class NativeResultsTest(unittest.TestCase):
    def test_complete_matching_native_matrix_passes(self):
        result, _ = evaluate(log(observations()))
        self.assertEqual((result['status'], result['observations']), ('PASS', 78))

    def test_natural_ltr_direction_is_valid_but_not_rtl(self):
        rows = observations()
        for row in rows:
            if row['expectedDirection'] == 0:
                row['snapshot']['selectionNativeRects'][0]['direction'] = -1
        self.assertEqual(evaluate(log(rows))[0]['status'], 'PASS')
        row = next(row for row in rows if row['expectedDirection'] == 1)
        row['snapshot']['selectionNativeRects'][0]['direction'] = -1
        self.assertEqual(evaluate(log(rows))[0]['status'], 'FAIL')

    def test_native_boolean_offsets_and_directions_cannot_pass_as_zero(self):
        for field in ('queryUtf16Offset', 'selectionUtf16Start', 'direction'):
            rows = observations()
            target = rows[0]['snapshot']
            if field == 'direction':
                target = target['selectionNativeRects'][0]
            target[field] = False
            with self.subTest(field=field):
                self.assertEqual(evaluate(log(rows))[0]['status'], 'FAIL')

    def test_unscaled_native_selection_fails_despite_app_pass_label(self):
        rows = observations()
        rows[3]['snapshot']['selectionNativeRects'][0]['rect'] = [10, 20, 20, 30]
        result, _ = evaluate(log(rows))
        self.assertEqual(result['status'], 'FAIL')
        self.assertFalse(result['results'][3]['checks']['selectionGeometry'])

    def test_rtl_wrong_edge_and_lost_direction_fail_separately(self):
        rows = observations()
        row = next(r for r in rows if r['sample'] == 'اختبار' and r['scale'] == 1)
        row['snapshot']['queryCaretNativeRect'] = [30, 20, 30, 40]
        row['snapshot']['selectionNativeRects'][0]['direction'] = -1
        result, _ = evaluate(log(rows))
        bad = next(r for r in result['results'] if r['caseId'] == row['caseId'])
        self.assertEqual(result['status'], 'FAIL')
        self.assertFalse(bad['checks']['caretEdges'])
        self.assertFalse(bad['checks']['selectionDirection'])
        self.assertTrue(bad['checks']['selectionGeometry'])

    def test_mixed_font_line_height_is_not_inferred_from_glyph_box(self):
        rows = observations()
        rows[0]['snapshot']['queryCaretNativeRect'] = [10, 15, 10, 45]
        self.assertEqual(evaluate(log(rows))[0]['status'], 'PASS')

    def test_missing_duplicate_receipt_and_malformed_cases_are_not_run(self):
        valid = observations()
        cases = [log(valid[:-1]), log(valid + [valid[0]]), log(valid, receipt=False),
                 log(valid) + '\nADAPTER_NATIVE_DONE {"checks":78}',
                 log(valid) + '\nADAPTER_NATIVE {invalid',
                 log(valid) + '\nADAPTER_NATIVE_ERROR failed']
        for text in cases:
            with self.subTest(text=text[-100:]):
                self.assertEqual(evaluate(text)[0]['status'], 'NOT_RUN')

    def test_wrong_matrix_native_text_and_engine_identity_are_not_run(self):
        for field, value, native in [('scale', 9, False), ('backend', 'other', False),
                                     ('text', 'other', True), ('textInputFound', False, True),
                                     ('engineBinaryPath', '', True)]:
            rows = observations()
            target = rows[0]['snapshot'] if native else rows[0]
            target[field] = value
            with self.subTest(field=field):
                self.assertEqual(evaluate(log(rows))[0]['status'], 'NOT_RUN')

    def test_nonfinite_native_values_fail_and_invalid_oracles_are_not_run(self):
        rows = observations()
        rows[0]['snapshot']['queryCaretNativeRect'][0] = float('nan')
        self.assertEqual(evaluate(log(rows))[0]['status'], 'FAIL')
        rows = copy.deepcopy(observations())
        rows[0]['expectedCaret'][0] = float('inf')
        self.assertEqual(evaluate(log(rows))[0]['status'], 'NOT_RUN')

    def test_invalid_shapes_and_repeated_glyphs_are_not_run(self):
        for mutate in (lambda r: r[0].update(snapshot=7),
                       lambda r: r[0].update(expectedCaret=[10, 40, 10, 20]),
                       lambda r: r[1].update(offset=0, expectedSelectionStart=0,
                                             expectedSelectionEnd=1),
                       lambda r: r[0].update(scale=True)):
            rows = observations()
            mutate(rows)
            self.assertEqual(evaluate(log(rows))[0]['status'], 'NOT_RUN')


if __name__ == '__main__':
    unittest.main()
