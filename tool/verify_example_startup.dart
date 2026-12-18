import 'dart:io';

import 'src/startup_smoke_verifier.dart';

Future<void> main(List<String> arguments) async {
  try {
    final modes = _parseModes(arguments);
    for (final mode in modes) {
      await _verifyMode(mode);
    }
  } on Object catch (error, stackTrace) {
    stderr
      ..writeln(error)
      ..writeln(stackTrace);
    exitCode = 1;
  }
}

List<String> _parseModes(List<String> arguments) {
  if (arguments.isEmpty) return const ['profile', 'release'];
  if (arguments.length != 1 || !arguments.single.startsWith('--mode=')) {
    throw const FormatException(
      'Usage: dart run tool/verify_example_startup.dart '
      '[--mode=profile|--mode=release]',
    );
  }

  final mode = arguments.single.substring('--mode='.length);
  if (mode != 'profile' && mode != 'release') {
    throw FormatException('Unsupported startup smoke mode: $mode');
  }
  return [mode];
}

Future<void> _verifyMode(String mode) async {
  stdout.writeln('Cleaning cached example build before macOS $mode smoke...');
  final clean = await Process.start(
    'flutter',
    const ['clean'],
    workingDirectory: 'example',
    mode: ProcessStartMode.inheritStdio,
  );
  final cleanExitCode = await clean.exitCode;
  if (cleanExitCode != 0) {
    throw ProcessException(
      'flutter',
      const ['clean'],
      'Example clean failed before macOS $mode startup smoke',
      cleanExitCode,
    );
  }

  await _buildForHost(mode);

  final productDirectory = mode == 'profile' ? 'Profile' : 'Release';
  final executable = File(
    'example/build/macos/Build/Products/$productDirectory/'
    'example.app/Contents/MacOS/example',
  );
  if (!executable.existsSync()) {
    throw StateError('Built executable not found: ${executable.path}');
  }

  await verifyStartupExecutable(executable.absolute.path);
  stdout.writeln('macOS $mode startup smoke passed.');
}

Future<void> _buildForHost(String mode) async {
  final host = await Process.run('uname', const ['-m']);
  final architecture = (host.stdout as String).trim();
  if (host.exitCode != 0 || !{'arm64', 'x86_64'}.contains(architecture)) {
    throw StateError('Unsupported startup smoke host: $architecture');
  }
  final overrides = await Directory.systemTemp.createTemp(
    'screen-size-startup-',
  );
  try {
    final config = File('${overrides.path}/Host.xcconfig');
    await config.writeAsString(
      'ARCHS = $architecture\nONLY_ACTIVE_ARCH = YES\n',
    );
    stdout.writeln('Building macOS $mode startup smoke for $architecture...');
    final arguments = [
      'build',
      'macos',
      '--$mode',
      '--dart-define=SCREEN_SIZE_ADAPTER_STARTUP_SMOKE=true',
    ];
    final build = await Process.start(
      'flutter',
      arguments,
      workingDirectory: 'example',
      mode: ProcessStartMode.inheritStdio,
      // Per-process configuration avoids old SDK multi-arch lipo failures on
      // newer Xcode without changing Flutter config or the checked-in runner.
      environment: {'XCODE_XCCONFIG_FILE': config.absolute.path},
    );
    final code = await build.exitCode;
    if (code != 0) {
      throw ProcessException(
        'flutter',
        arguments,
        'macOS $mode build failed',
        code,
      );
    }
  } finally {
    await overrides.delete(recursive: true);
  }
}
