@TestOn('vm')
library;

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import '../tool/src/startup_smoke_verifier.dart';

void main() {
  final child = File('test/fixtures/startup_smoke_child.dart').absolute.path;
  Future<void> run(String mode) => verifyStartupExecutable(
    'dart',
    arguments: [child, mode],
    launchTimeout: Duration(
      seconds: mode == 'missing' || mode == 'timeout' ? 2 : 10,
    ),
    shutdownTimeout: const Duration(seconds: 1),
  );
  test('requires authenticated receipt and clean exit', () async {
    await run('success');
  });
  for (final mode in [
    'missing',
    'timeout',
    'failed',
    'framework-error',
    'nonzero',
    'bad-token',
  ]) {
    test('rejects $mode even if a process otherwise exits zero', () async {
      await expectLater(run(mode), throwsA(isA<StateError>()));
    });
  }
  test('process launch failure releases the server', () async {
    await expectLater(
      verifyStartupExecutable('/does-not-exist/smoke-child'),
      throwsA(isA<StateError>()),
    );
  });
}
