#!/usr/bin/env python3
"""Build an isolated current-source app and check real UIKit input geometry.

Exit 0: complete native geometry pass; 1: complete but failing geometry;
2: invalid/incomplete run. This is not physical-device or real IME acceptance.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import signal
import subprocess
import tempfile
from urllib.parse import unquote, urlparse

from results import evaluate


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def normalized_engine(path):
    arches = subprocess.check_output(['lipo', '-archs', str(path)], text=True).split()
    hashes = {}
    with tempfile.TemporaryDirectory(prefix='ssa-engine-identity-') as directory:
        for arch in arches:
            copy = Path(directory) / arch
            subprocess.run(['lipo', str(path), '-thin', arch, '-output', str(copy)], check=True)
            subprocess.run(['codesign', '--remove-signature', str(copy)], check=True)
            subprocess.run(['strip', '-x', '-S', str(copy)], check=True)
            hashes[arch] = digest(copy)
    return hashes


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sdk', required=True, type=Path)
    parser.add_argument('--device', required=True, help='Booted iOS simulator UDID')
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[3]
    fixture = Path(__file__).resolve().parent
    output = args.output.resolve()
    # Preserve every previous record and never build in the user's worktree.
    if output.exists():
        parser.error('--output must be a new directory')
    if platform.system() != 'Darwin':
        parser.error('Native verification requires macOS and Xcode')
    output.mkdir(parents=True)
    manifest = {'status': 'NOT_RUN', 'complete': False,
                'realDeviceAcceptance': False, 'realImeAcceptance': False}
    sdk = args.sdk.resolve()
    bundle = 'com.example.ssa.nativeinputverification'
    env = dict(os.environ, FLUTTER_ROOT=str(sdk),
               PATH=str(sdk / 'bin') + os.pathsep + os.environ['PATH'])

    def run(name, command, cwd, timeout=600):
        with (output / f'{name}.log').open('w') as log:
            process = subprocess.Popen(command, cwd=cwd, env=env, stdout=log,
                                       stderr=subprocess.STDOUT, start_new_session=True)
            try:
                code = process.wait(timeout=timeout)
            except (subprocess.TimeoutExpired, KeyboardInterrupt):
                # Include build children; a timed-out console must not leave
                # this verification app running in the supplied simulator.
                try:
                    os.killpg(process.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                process.wait()
                if name == 'native':
                    subprocess.run(['xcrun', 'simctl', 'terminate', args.device, bundle],
                                   stdout=log, stderr=subprocess.STDOUT, timeout=15)
                raise
        if code:
            raise RuntimeError(f'{name} exited {code}; see {name}.log')

    try:
        manifest['sdk'] = json.loads(subprocess.check_output(
            [str(sdk / 'bin/flutter'), '--version', '--machine'], env=env, text=True))
        dirty_sdk = subprocess.check_output(
            ['git', 'status', '--porcelain', '--untracked-files=normal', '--',
             'packages', 'engine', 'bin/internal'],
            cwd=sdk, text=True)
        if dirty_sdk.strip():
            raise RuntimeError('Modified SDK source is not official-SDK acceptance')
        devices = json.loads(subprocess.check_output(
            ['xcrun', 'simctl', 'list', 'devices', '--json'], text=True))
        if not any(d['udid'] == args.device and d['state'] == 'Booted'
                   for group in devices['devices'].values() for d in group):
            raise RuntimeError('--device must identify a booted simulator')
        paths = subprocess.check_output(
            ['git', 'ls-files', '--cached', '--others', '--exclude-standard', '-z'],
            cwd=root).decode().split('\0')
        workspace = output / 'workspace'
        hashes = {}
        for relative in sorted(set(paths)):
            source = root / relative
            if not relative or not source.is_file():
                continue
            destination = workspace / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, destination)
            hashes[relative] = digest(source)
        manifest['sourceFiles'] = hashes
        example = workspace / 'example'
        shutil.copy2(fixture / 'probe.dart', example / 'lib/main_native_input_probe.dart')
        delegate = example / 'ios/Runner/AppDelegate.swift'
        source = delegate.read_text()
        marker = 'GeneratedPluginRegistrant.register(with: flutterEngine)'
        if source.count(marker) != 1 or 'installNativeInputProbe' in source:
            raise RuntimeError('Unsupported example AppDelegate; no source rewritten')
        delegate.write_text(source.replace(marker, marker + '\n    installNativeInputProbe()') +
                            '\n' + (fixture / 'observer.swift').read_text())
        pbx = example / 'ios/Runner.xcodeproj/project.pbxproj'
        pbx.write_text(pbx.read_text().replace('com.example.example', bundle))
        run('pubget', ['flutter', 'pub', 'get'], workspace)
        run('config', ['flutter', 'build', 'ios', '--simulator', '--debug', '--config-only',
                       '--target=lib/main_native_input_probe.dart',
                       '--dart-define=ADAPTER_SELECTION_EXIT=true'], example)
        for config in (workspace / '.dart_tool/package_config.json',
                       example / '.dart_tool/package_config.json'):
            package = next(p for p in json.loads(config.read_text())['packages']
                           if p['name'] == 'flutter')
            uri = urlparse(package['rootUri'])
            resolved = (Path(unquote(uri.path)) if uri.scheme == 'file'
                        else config.parent / unquote(uri.path)).resolve()
            if resolved != sdk / 'packages/flutter':
                raise RuntimeError('Dependency resolution used another Flutter SDK')
        run('build', ['xcodebuild', '-workspace', 'ios/Runner.xcworkspace', '-scheme', 'Runner',
                      '-configuration', 'Debug', '-sdk', 'iphonesimulator', '-destination',
                      'generic/platform=iOS Simulator', f'ARCHS={platform.machine()}',
                      'ONLY_ACTIVE_ARCH=YES', 'CODE_SIGNING_ALLOWED=NO',
                      '-derivedDataPath', str(output / 'derived'), '-quiet', 'build'], example)
        app = output / 'derived/Build/Products/Debug-iphonesimulator/Runner.app'
        engine = app / 'Frameworks/Flutter.framework/Flutter'
        official = (sdk / 'bin/cache/artifacts/engine/ios/Flutter.xcframework/'
                    'ios-arm64_x86_64-simulator/Flutter.framework/Flutter')
        built, original = normalized_engine(engine), normalized_engine(official)
        if not built or any(original.get(arch) != sha for arch, sha in built.items()):
            raise RuntimeError('App engine content differs from selected official SDK')
        manifest['normalizedAppEngine'] = built
        manifest['normalizedSdkEngine'] = original
        manifest['engineSha256'] = digest(engine)
        run('install', ['xcrun', 'simctl', 'install', args.device, str(app)], example, 90)
        run('native', ['xcrun', 'simctl', 'launch', '--console-pty', args.device, bundle], example, 120)
        verdict, rows = evaluate((output / 'native.log').read_text())
        (output / 'results.json').write_text(json.dumps(rows, indent=2, ensure_ascii=False) + '\n')
        if verdict['complete']:
            loaded = {row['snapshot']['engineBinaryPath'] for row in rows}
            if any(digest(Path(path)) != manifest['engineSha256'] for path in loaded):
                raise RuntimeError('Loaded engine differs from verified app engine')
            manifest['loadedEngineMatches'] = True
        manifest.update(verdict)
    except (OSError, ValueError, KeyError, StopIteration, RuntimeError,
            subprocess.SubprocessError) as error:
        manifest.update(status='NOT_RUN', complete=False, error=str(error))
    (output / 'manifest.json').write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + '\n')
    print(f"{manifest['status']}: {output}")
    return {'PASS': 0, 'FAIL': 1, 'NOT_RUN': 2}[manifest['status']]


if __name__ == '__main__':
    raise SystemExit(main())
