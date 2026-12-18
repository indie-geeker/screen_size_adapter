import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';

/// Installed only by the packaged startup check, never by the normal example.
class StartupSmoke {
  StartupSmoke({
    required this.report,
    required this.terminate,
    this.settleTime = const Duration(seconds: 1),
  });

  final Future<void> Function(String status, String? error) report;
  final void Function(int code) terminate;
  final Duration settleTime;
  void Function(FlutterErrorDetails)? _previousFlutterError;
  bool Function(Object, StackTrace)? _previousPlatformError;
  Timer? _timer;
  bool _failed = false;
  bool _finished = false;
  bool _disposed = false;

  void install() {
    _previousFlutterError = FlutterError.onError;
    _previousPlatformError = PlatformDispatcher.instance.onError;
    FlutterError.onError = _onFlutterError;
    PlatformDispatcher.instance.onError = _onPlatformError;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed && !_failed) _timer = Timer(settleTime, _ready);
    });
  }

  void _onFlutterError(FlutterErrorDetails details) {
    _fail(details.exceptionAsString());
    _previousFlutterError?.call(details);
  }

  bool _onPlatformError(Object error, StackTrace stack) {
    _fail('$error');
    return true;
  }

  void _fail(String error) {
    if (_disposed || _finished || _failed) return;
    _failed = true;
    _timer?.cancel();
    unawaited(_finishFailure(error));
  }

  Future<void> _finishFailure(String error) async {
    try {
      await report('failed', error);
    } catch (_) {
      /* A missing verifier must also fail the check. */
    } finally {
      if (!_disposed) {
        _finished = true;
        terminate(1);
      }
    }
  }

  Future<void> _ready() async {
    if (_disposed || _failed || _finished) return;
    try {
      await report('ready', null);
    } catch (error) {
      _fail('$error');
      return;
    }
    if (!_disposed && !_failed) {
      _finished = true;
      terminate(0);
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    if (FlutterError.onError == _onFlutterError) {
      FlutterError.onError = _previousFlutterError;
    }
    if (PlatformDispatcher.instance.onError == _onPlatformError) {
      PlatformDispatcher.instance.onError = _previousPlatformError;
    }
  }
}

void installStartupSmoke() {
  final port = int.tryParse(
    Platform.environment['SCREEN_SIZE_ADAPTER_SMOKE_PORT'] ?? '',
  );
  final token = Platform.environment['SCREEN_SIZE_ADAPTER_SMOKE_TOKEN'];
  StartupSmoke(
    terminate: exit,
    report: (status, error) async {
      if (port == null || token == null) {
        throw StateError('Missing startup verifier');
      }
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: const Duration(seconds: 3),
      );
      try {
        socket.writeln(
          jsonEncode({'token': token, 'status': status, 'error': error}),
        );
        await socket.flush();
      } finally {
        socket.destroy();
      }
    },
  ).install();
}
