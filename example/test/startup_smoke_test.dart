import 'dart:async';
import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:example/startup_smoke.dart';

class _BrokenApp extends StatelessWidget {
  const _BrokenApp();
  @override
  Widget build(BuildContext context) =>
      throw StateError('injected build failure');
}

void main() {
  testWidgets('successful first frame reports ready before zero exit', (
    tester,
  ) async {
    final reports = <String>[];
    final codes = <int>[];
    final smoke = StartupSmoke(
      report: (status, _) async {
        reports.add(status);
      },
      terminate: codes.add,
      settleTime: const Duration(milliseconds: 10),
    );
    smoke.install();
    addTearDown(smoke.dispose);
    await tester.pumpWidget(const SizedBox());
    expect(codes, isEmpty);
    await tester.pump(const Duration(milliseconds: 10));
    expect(reports, ['ready']);
    expect(codes, [0]);
  });
  testWidgets('a failed root build cannot become a first-frame success', (
    tester,
  ) async {
    final reports = <String>[];
    final codes = <int>[];
    final smoke = StartupSmoke(
      report: (status, _) async {
        reports.add(status);
      },
      terminate: codes.add,
      settleTime: const Duration(milliseconds: 10),
    );
    smoke.install();
    addTearDown(smoke.dispose);
    await tester.pumpWidget(const _BrokenApp());
    expect(tester.takeException(), isA<StateError>());
    await tester.pump(const Duration(seconds: 2));
    expect(reports, ['failed']);
    expect(codes, [1]);
  });
  testWidgets('platform async errors report failure', (tester) async {
    final codes = <int>[];
    final smoke = StartupSmoke(
      report: (status, error) async {
        expect(status, 'failed');
        expect(error, contains('async failure'));
      },
      terminate: codes.add,
    );
    smoke.install();
    addTearDown(smoke.dispose);
    expect(
      PlatformDispatcher.instance.onError!(
        StateError('async failure'),
        StackTrace.current,
      ),
      true,
    );
    await tester.pump();
    expect(codes, [1]);
  });
  testWidgets('reporting failure cannot produce zero exit', (tester) async {
    final codes = <int>[];
    final smoke = StartupSmoke(
      report: (_, __) async => throw StateError('no verifier'),
      terminate: codes.add,
      settleTime: const Duration(milliseconds: 1),
    );
    smoke.install();
    addTearDown(smoke.dispose);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(codes, [1]);
  });
  testWidgets('an error during the success receipt overrides zero exit', (
    tester,
  ) async {
    final pending = Completer<void>();
    var readyStarted = false;
    final codes = <int>[];
    final smoke = StartupSmoke(
      report: (status, _) {
        if (status == 'ready') {
          readyStarted = true;
          return pending.future;
        }
        return Future.value();
      },
      terminate: codes.add,
      settleTime: const Duration(milliseconds: 1),
    );
    smoke.install();
    addTearDown(smoke.dispose);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(readyStarted, isTrue);
    FlutterError.reportError(
      FlutterErrorDetails(exception: StateError('late build failure')),
    );
    expect(tester.takeException(), isA<StateError>());
    pending.complete();
    await tester.pump();
    expect(codes, [1]);
  });
  testWidgets('disposing restores error handlers and cancels completion', (
    tester,
  ) async {
    final previousFlutter = FlutterError.onError;
    final previousPlatform = PlatformDispatcher.instance.onError;
    final codes = <int>[];
    final smoke = StartupSmoke(report: (_, __) async {}, terminate: codes.add);
    smoke.install();
    await tester.pumpWidget(const SizedBox());
    smoke.dispose();
    await tester.pump(const Duration(seconds: 2));
    expect(codes, isEmpty);
    expect(FlutterError.onError, previousFlutter);
    expect(PlatformDispatcher.instance.onError, previousPlatform);
  });
}
