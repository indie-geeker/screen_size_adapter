import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Requires an authenticated first-frame receipt AND a clean process exit.
/// A socket is used because native GUI stdout may not reach the parent process.
Future<void> verifyStartupExecutable(
  String executable, {
  List<String> arguments = const [],
  Duration launchTimeout = const Duration(seconds: 45),
  Duration shutdownTimeout = const Duration(seconds: 5),
}) async {
  final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final token =
      List.generate(
        24,
        (_) => Random.secure().nextInt(256),
      ).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
  final receipt = Completer<void>();
  final fatal = Completer<void>();
  final sockets = <Socket>[];
  final logs = <String>[];
  Process? process;
  Future<int>? processExit;
  var exited = false;
  final subscription = server.listen((socket) {
    sockets.add(socket);
    socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first
        .then(
          (line) {
            if (receipt.isCompleted) return;
            try {
              final data = jsonDecode(line) as Map<String, dynamic>;
              if (data['token'] != token || data['status'] != 'ready') {
                throw StateError('Invalid or failed startup receipt: $data');
              }
              receipt.complete();
              socket.destroy();
            } catch (error, stack) {
              receipt.completeError(error, stack);
            }
          },
          onError: (Object error, StackTrace stack) {
            if (!receipt.isCompleted) receipt.completeError(error, stack);
          },
        );
  });

  void capture(String source, String line) {
    logs.add('[$source] $line');
    if (!fatal.isCompleted &&
        [
          'Unhandled Exception',
          '[ERROR:flutter/runtime',
          'EXCEPTION CAUGHT BY',
          'Another exception was thrown:',
        ].any(line.contains)) {
      fatal.completeError(StateError('Fatal startup log: $line'));
    }
  }

  // Attach error handlers before launching a child that can reply immediately.
  final done = Future.wait<void>([
    receipt.future,
    fatal.future,
  ], eagerError: true);
  done.ignore();
  // fatal completes normally only after a clean exit, otherwise it fails early.
  try {
    process = await Process.start(
      executable,
      arguments,
      environment: {
        'SCREEN_SIZE_ADAPTER_SMOKE_PORT': '${server.port}',
        'SCREEN_SIZE_ADAPTER_SMOKE_TOKEN': token,
      },
    );
    final stdoutDone = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .forEach((line) => capture('stdout', line));
    final stderrDone = process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .forEach((line) => capture('stderr', line));
    processExit = process.exitCode.then((code) {
      exited = true;
      return code;
    });
    final cleanExit = () async {
      final code = await processExit!;
      await Future.wait([stdoutDone, stderrDone]);
      if (code != 0) throw StateError('Startup process exited with code $code');
      if (!fatal.isCompleted) fatal.complete();
    }();
    await Future.wait([
      done,
      cleanExit,
    ], eagerError: true).timeout(launchTimeout);
  } catch (error) {
    throw StateError('Startup verification failed: $error\n${logs.join('\n')}');
  } finally {
    if (!exited && process != null) {
      process.kill(ProcessSignal.sigterm);
      try {
        await processExit!.timeout(shutdownTimeout);
      } on TimeoutException {
        process.kill(ProcessSignal.sigkill);
        await processExit;
      }
    }
    for (final socket in sockets) {
      socket.destroy();
    }
    await subscription.cancel();
    await server.close();
    // Settle all outstanding futures, including failures before Process.start.
    if (!receipt.isCompleted) receipt.complete();
    if (!fatal.isCompleted) fatal.complete();
    try {
      await done;
    } catch (_) {
      /* Preserve the original failure. */
    }
  }
}
