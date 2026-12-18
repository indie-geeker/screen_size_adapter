import 'dart:async';
import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> arguments) async {
  final mode = arguments.single;
  if (mode == 'missing') return;
  if (mode == 'timeout') {
    Timer.periodic(const Duration(seconds: 1), (_) {});
    return;
  }
  final port = int.parse(
    Platform.environment['SCREEN_SIZE_ADAPTER_SMOKE_PORT']!,
  );
  final socket = await Socket.connect(InternetAddress.loopbackIPv4, port);
  socket.writeln(
    jsonEncode({
      'token':
          mode == 'bad-token'
              ? 'wrong-token'
              : Platform.environment['SCREEN_SIZE_ADAPTER_SMOKE_TOKEN'],
      'status': mode == 'failed' ? 'failed' : 'ready',
    }),
  );
  await socket.flush();
  await socket.close();
  socket.destroy();
  if (mode == 'framework-error') {
    stderr.writeln(
      'EXCEPTION CAUGHT BY WIDGETS LIBRARY: injected build failure',
    );
  }
  if (mode == 'nonzero') exitCode = 7;
}
