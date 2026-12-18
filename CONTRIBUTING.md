# Contributing

Use the standard Flutter binding and keep the root adapter scoped to its FlutterView. Use the explicit `ScreenSizeAdapter.contextMenuBuilder` for Flutter editing menus. Do not modify the SDK or reintroduce a global view registry, wire-protocol rewriting or hidden per-field compensation.

## Package and example checks

Run analysis, snippet verification and behavior tests on Flutter 3.29.0 and the current stable SDK. Record the exact version used. When switching SDKs, run pub get again so package resolution matches the executable.

Ensure `dart` and `flutter` on PATH belong to the same selected SDK: the verification scripts also launch `flutter` by name. For a release candidate, record its Git commit and fixed SDK revision; a later floating-stable CI run does not certify that earlier candidate. Use a clean checkout for checks that resolve dependencies or rebuild the example, and inspect any lockfile changes before committing.

```sh
flutter pub get
flutter analyze
dart run tool/verify_readme_snippets.dart
flutter test tool/snippets/widget_test.dart
flutter test --coverage
dart run tool/check_coverage.dart --minimum=85
flutter test --platform chrome test/web_context_menu_test.dart
(cd example && flutter pub get && flutter analyze && flutter test)
```

Run the formatting and package-release checks below only with the current stable SDK, matching CI. Dart 3.7 and newer formatters produce different output; do not reformat the project with the minimum SDK.

```sh
dart format --output=none --set-exit-if-changed lib test tool example/lib example/test
dart doc --dry-run
flutter pub publish --dry-run
```

README Dart snippets have canonical analyzed fixtures in `tool/snippets` and `test/fixtures` (the Web startup fixture must be inside `test/` for the browser runner). Update both languages and the fixture together. Tests should verify visible geometry and real behavior, including input state through scale changes, rather than literal implementation text.

Default wheel input uses layout units: input 60 at scale 2 displays a movement of 120 native logical pixels. Menu tests must compare rendered bounds through the actual Overlay transform and cover RTL, internal/ancestor scrolling, parent paint transforms and default editing actions. Check the first painted frame on SDKs supporting passive frame callbacks; older SDKs must correct paint movement by the next frame. Idle/removed menus must not keep scheduling frames. Neither behavior needs a replacement input widget.

The Chrome widget tests verify browser-default gating and run the README Web startup fixture, including awaiting opt-in and rendering the Flutter menu. They mock the engine context-menu channel acknowledgement; they do not certify browser-native menus or clipboard permissions. Keep browser menu policy an explicit application choice.

Keep `config.designSize` for the reference canvas and `metrics.layoutSize` for the available layout. Numeric regressions must cover bounds rescuing ratio overflow/underflow, unrepresentable layout/asset density, root-transform inversion and zero-sized view startup. Disabled scaling bypasses calculations and bounds, but invalid configuration still fails.

## Native and release acceptance

Verify the example on actual target devices. See the [verification guide](tool/verification/README.md) for package menu/wheel checks and separate default-SDK menu diagnostics. Package CI is a regression gate, not proof of UIKit, Android IME, Windows multi-window or accessibility correctness.

```sh
(
  cd example &&
  flutter build ios --simulator --config-only &&
  xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner \
    -configuration Debug -sdk iphonesimulator \
    -destination 'generic/platform=iOS Simulator' \
    ARCHS="$(uname -m)" ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO -quiet build
)
dart run tool/verify_example_startup.dart
```

The startup command builds and launches macOS profile and release executables for the host architecture, using a temporary per-process Xcode configuration. It leaves global Flutter settings and the runner unchanged; it does not certify universal binaries. It requires an authenticated loopback success receipt after the first-frame settling interval, a zero exit, and no framework/async startup failure. `startup_smoke_verifier_test.dart` fault-injects missing/failed/invalid receipts, framework logs, non-zero exits and timeouts; the example's startup tests exercise real Flutter error callbacks and errors racing with success reporting. The example grants outbound network access for this local-only check. Apple CI compiles the simulator for the runner host architecture (avoiding the old SDK's multi-architecture lipo verification incompatibility on newer Xcodes). It compiles the explicit-engine UIScene runner on both Flutter 3.29.0 and current stable and rejects automatic runner rewrites. Neither this smoke test nor a simulator build proves physical-device behavior. The manually runnable default-SDK menu diagnostics retain seven failing checks on Flutter 3.47.4; they must pass before claiming those default/system-menu paths are supported. They do not test the package's menu builder. Native acceptance is additionally required for native-input claims, because framework-only tests cannot prove engine input geometry.

Version 2.0.0 is released with documented iOS native-input limitations. Do not claim complete native-input support until the relevant diagnostics and target-device matrix pass. Record SDK revision, platform, observed result and evidence; never weaken the expected geometry merely to make CI green.

Use the reproducible iOS native-input gate in `tool/verification/native_input/verify.py` for caret edges, full selection rectangles, writing direction and programmatic composing geometry. Its read-only UIKit observer runs only in an isolated example copy; the runner verifies source/SDK resolution and engine identity. The public-control characterization is `flutter test tool/verification/public_input_control_test.dart`. Passing that characterization establishes an extension-point limitation, not a native fix. Keep SDK patches, private runtime hooks and protocol compensation out of this package; under the official-SDK contract, unresolved native failures continue to block native-input release acceptance.

For a development prerelease, retain its prerelease suffix and documented limitations, verify that the exact version is unused on pub.dev, and check the package with `flutter pub publish --dry-run`. Keep the changelog entry unreleased until the release is finalized. A prerelease upload does not resolve the outstanding stable-release acceptance work.

## Pull requests

Describe the behavior change and validation, update public API/migration docs, and preserve unrelated work. Keep local experiments and evidence in ignored `docs/local/`; do not include them in the pub package.

Menu state regressions belong in `context_menu_lifecycle_test.dart`, registered by the Chrome entry point as well. Cover composing range/caret replacement at fractional and integer scales; hidden/revealed editors; interactive-selection, read-only and obscuring changes; stale callbacks; editor/menu keyboard focus and app Actions overrides. Linux shortcut mappings verify framework command routing with editor-focus positive controls; do not use them as proof of macOS/Web platform-forwarded keys. Assert image density against `createLocalImageConfiguration` when the root MediaQuery overrides DPR.

Also compare consuming and non-consuming app Actions, Escape with editor/menu focus, collapsed X/Y transforms and valid planar transforms with zero Z scale. Delay clipboard completion to test disposal, controller replacement and capability changes for menu buttons and focused-menu framework paste; include an unchanged-target control, formatters, editing callbacks and clipboard failures. Custom paste overrides may delegate to the guarded default through `callingAction`; editor-focused or platform-native paste still follows the SDK. Editor-focus Escape controls on raw EditableText must provide selection handles so the SDK considers its toolbar visible; separately check that a handle-free focused menu closes without dismissing a parent route.

Use custom application `ActionDispatcher` controls to verify that one focused-menu command is dispatched once to the editor's resolved Action, with the editor's context, application overrides and key-event result preserved. Check global and field-only scopes and dispatchers overriding either invocation entry independently. Geometry regressions must also cover finite perspective matrices whose projected glyph/caret bounds or secondary-click anchors become non-finite; invalid geometry must not reach toolbar layout or leave an actionable menu. Retain ordinary finite perspective and zero-Z planar controls, including real secondary pointer events with the transform above the Overlay.
