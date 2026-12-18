# Menu, scrolling and native verification

The supported Flutter menu builder and default scrolling behavior are covered by package regression tests, using an unmodified Flutter SDK:

```sh
flutter test test/context_menu_test.dart test/context_menu_updates_test.dart test/context_menu_lifecycle_test.dart test/wheel_scroll_test.dart
flutter test --platform chrome test/web_context_menu_test.dart
```

- Set `contextMenuBuilder: ScreenSizeAdapter.contextMenuBuilder` on editable widgets. Tests check actual visible menu placement, normalized RTL/multiline glyph bounds, collapsed carets, scale changes, internal field scrolling, outer desktop scrolling, parent paint transforms, secondary clicks, Cupertino menus and default clipboard actions. Movement is checked on the first painted frame on SDKs supporting passive frame callbacks, or the next frame on older SDKs such as Flutter 3.29.0. Idle menus must settle and closing them must invalidate or remove pending callbacks.
- On Web, applications must first await `BrowserContextMenu.disableContextMenu()` to use the Flutter menu. Chrome widget tests verify both the unchanged browser default and the README opt-in fixture, with the engine context-menu channel acknowledgement mocked. Actual browser-native menu suppression and clipboard permissions remain browser acceptance checks.
- Accessibility regressions send semantic focus to a menu button, settle the resulting frame, then activate it. They check that the menu remains available, the selected range survives, clipboard actions run once, and paste restores the caret. Chrome tests cover insertion and replacement at 0.75, 1.25 and 2 times scale with the clipboard channel mocked; real DOM focus, browser permissions and native clipboard contents still require browser acceptance.
- Selection updates made by the application in the same event as a menu focus change must survive, with `selectAllOnFocus` both enabled and disabled on SDKs exposing that option. Older SDKs exercise their default desktop/Web select-all policy and skip only the unavailable opt-out cases. Subsequent controller updates invalidate any queued focus restoration. Runtime browser-menu switching uses the README fixture to close the open Flutter toolbar before enabling browser menus, then verifies that Flutter menus can be enabled again.
- `context_menu_updates_test.dart` checks fixed-box font changes for selected text and collapsed carets at 0.75, 1.25 and 2 times scale, with a two-frame bound and idle/close cleanup. It also checks that `EditableText.onSelectionChanged` agrees with the restored selection on menu focus, focus return and closure, and that an application can update the selection from the restoration callback. The Chrome entry point registers the same regressions.
- Keep stock ListView and NestedScrollView. A wheel delta of 60 adds 60 layout units to the scroll offset; visible movement is `60 × scale` native logical units. Nested scrolling also checks the transition from outer to inner content. No wheel normalization is applied.

- `context_menu_lifecycle_test.dart` independently exercises composing-state paste, hidden/revealed source visibility, live capability changes and captured callbacks. Both SDKs and Chrome run the shared cases; VM Linux mappings also check all four editing shortcuts with editor/menu focus and application action overrides. These remain framework/channel checks, not real IME or native clipboard acceptance.
- The lifecycle suite also checks Escape focus/selection restoration, non-consuming app Actions, collapsed paint transforms and zero-Z planar transforms. Delayed clipboard reads cover removal/disposal, controller replacement and capability changes for toolbar paste and focused-menu framework paste, alongside unchanged-target controls, formatters, editing callbacks and failure reporting. The menu guards its default paste after the clipboard await; application overrides retain ownership unless they delegate through `callingAction`. Editor-focused and platform-native paste keep SDK behavior.
- Custom application `ActionDispatcher` controls compare editor/menu focus: one framework editing command must reach the dispatcher once with the resolved editor Action and context, preserving application overrides and key-event results. Geometry controls reject non-finite projected glyph/caret bounds and secondary-click anchors before toolbar layout, including finite perspective matrices that project through infinity; ordinary finite perspective and zero-Z planar transforms remain valid. These checks cover the package Flutter menu, not engine rendering or platform-forwarded shortcuts.
- Right-click tracking regressions use real framework secondary gestures, test parent translation with and without an adapter and nested Overlays, and reopen at the same screen position. Sliver lifecycle regressions check zero painted opacity (even when semantics are retained), offstage/paint visibility, captured callbacks and usable reopening. Disabled-source-Action controls run in VM and Chrome using F2 mapped to the Copy intent, so the application's dispatcher must still see one attempt without executing the disabled action.
- Runtime policy regressions run three enable/disable cycles for both standard and package builders with semantics enabled, using secondary gestures after each awaited change. The context-menu channel acknowledgement is mocked: this establishes framework reentry, not browser-owned popup dismissal or native mouse-event recovery.
- Real Chrome on Flutter 3.29.0 additionally reproduces a DOM input synchronization failure when a focused `TextField` under `ClipRect` is scaled to zero and revealed: text can be cleared. A pure Flutter control with no adapter/menu reproduces it; the unclipped control does not. Unfocus before hiding, reveal, then refocus preserves text in the tested scenario. Keep this browser lifecycle check separate from mocked widget regressions: a closed menu does not prove the input connection is safe.

## Default SDK menu diagnostics

These separate diagnostics check SDK anchor getters and explicit SystemContextMenu construction, bypassing the package menu builder. They retain correct geometry assertions so known default-path failures remain visible; they are not regression gates for the supported builder.

Run them from a source checkout; the fixtures are excluded from the published package. Record the package commit and actual Flutter SDK revision alongside the result.

```sh
flutter test tool/verification/sdk_coordinate_acceptance_test.dart tool/verification/sdk_framework_acceptance_test.dart
```

The seven menu cases fail on unmodified Flutter 3.47.4 (framework revision `9584c6713b`, Dart 3.13.3). There is no expected-failure wrapper, skip or inverted assertion. Use the manually triggered `Default SDK menu diagnostics` workflow to evaluate another official SDK. A zero exit code would establish these default-anchor checks only.

Expected coordinates come from selected glyphs transformed to native logical coordinates for both LTR and RTL. The package builder instead computes its own normalized glyph/caret bounds and converts them into the actual Overlay's local coordinates; it does not change SDK getters or SystemContextMenu. The adapter disables system context menus at non-identity scales, and the builder always uses Flutter menus, including on iOS.

The former four wheel checks demanded scale-independent visible distance. That is not this package's scrolling contract; they have been replaced by the package wheel regression tests above. Retaining default wheel behavior is intentional and does not require SDK changes.

## Native input acceptance

### Reproducible iOS native input checks

Run from a Git source checkout on macOS with Xcode, Python 3 and an already booted iOS simulator. Supply the exact official Flutter SDK path, simulator UDID and a new output directory:

```sh
python3 -m unittest discover -s tool/verification/native_input -p 'test_*.py'
flutter test tool/verification/public_input_control_test.dart
python3 tool/verification/native_input/verify.py \
  --sdk /absolute/path/to/flutter \
  --device BOOTED_IOS_SIMULATOR_UDID \
  --output docs/local/native-input-new-run
```

Repeat with Flutter 3.29.0 and the chosen current stable SDK. The command copies the complete current tracked/untracked source, injects a read-only UIKit observer into that copy, and builds for the host architecture. It checks the selected SDK's source, dependency resolution, built/loaded engine and normalized official engine identity. It changes neither the original worktree nor the SDK, and does not manage the supplied simulator's lifecycle. The native fixtures and tool are excluded from the pub archive.

The 78-observation matrix covers Latin, Arabic/RTL, Chinese/emoji and a multi-codepoint emoji, scales 1→2→0.75→1.25→1, translation, internal scrolling and blur/refocus. Expected selection/composing rectangles come from visible Flutter glyphs transformed through the actual RenderView to native logical coordinates. Native caret horizontal edges and direction are checked independently. Natural writing direction is accepted for the LTR samples; RTL requires the RTL direction that the engine uses to choose its caret edge. A single glyph's height is not used as a painted caret-height oracle in mixed-font runs; these checks do not certify every caret-height case.

Exit `0` requires a complete, matching native matrix; `1` means complete observations with failed native geometry; `2` means an invalid/incomplete run, including build failure, missing/duplicate data, changed text or engine mismatch. The Python evaluator recomputes results instead of trusting the app's PASS labels. A successful app process exit is not native acceptance. Programmatic composing and a simulator are not real IME or physical-device release acceptance.

Official Flutter 3.29.0 and 3.47.7 retain the non-identity native caret/selection geometry and identity RTL caret failures. The public `TextInputControl` callbacks run alongside default platform delivery; they cannot replace it. Installing a custom control also changes subsequent platform field configurations to `TextInputType.none`, while restoring the platform control removes the custom observer. The characterization tests retain this distinction. Keep ordinary system keyboard behavior and the official-SDK package contract; do not present disabled native capabilities or private implementation interception as the fix.

Run a normal app with the standard binding and the production adapter on the candidate SDK. Do not use flutter_test input mocks as engine evidence. Record SDK revision, engine identity, OS, device and build mode.

Check scales 1, 2, 0.75 and 1.25, then return to 1. Include translation, internal field scrolling, blur/refocus, switching fields, Latin, Arabic/RTL, Chinese and multi-codepoint emoji. Compare native caret, selection and composing rectangles against visible glyph geometry converted through the actual RenderView into native coordinates. Check writing direction independently. Missing samples or incomplete suites must fail, not count as a pass.

Additionally exercise real IME composition/candidates, drag handles, the package Flutter menu, autofill, keyboard insets, accessibility, Android devices and iOS physical-device release builds. Test default/system menus separately if claiming support for them. Programmatically setting composing text is insufficient evidence for IME acceptance. Retain raw observations locally under `docs/local/` and summarize limitations in the release decision.

The menu builder does not repair native caret, selection or composing geometry. Development-branch completion and native release acceptance are separate decisions.

For Web menu switching, first close any browser-owned popup (Escape or a click outside it), then await the documented policy change and issue a fresh complete right-click gesture. Record the actual SDK policy flag, DOM pointer down/up/contextmenu events, Flutter pointer events and whether the menu builder ran. A native popup can consume mouse-up; a widget test with a mocked acknowledgement cannot establish recovery of that native input sequence. Compare a stable standard builder with the package builder before attributing a failure to this package. Wait for the editor and menu to finish their focus/layout update before asserting the visible result; test-fixture asynchronous preparation is not a failed user gesture.

With Web semantics enabled, hiding and revealing a focused input through `SliverOffstage` in a `CustomScrollView` can clear its text on Flutter 3.29.0 and 3.47.4. The standard SDK menu reproduces this too; dismissing a Flutter toolbar does not close the native input connection. Unfocus the editor before hiding, reveal it, then request focus again. Keep this DOM lifecycle boundary separate from the package's menu-visibility guarantee and test it with the actual browser, not a mocked clipboard/input channel.
