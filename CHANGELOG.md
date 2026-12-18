# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [2.0.0] - 2026-10-18

- Release the root-viewport adapter and Flutter selection-menu improvements from the 2.0 development series with standard Flutter bindings.
- **BREAKING:** Replace the 1.0 binding-level API with `ScreenSizeAdapter(config: ..., child: ...)` above the app. Remove the custom binding, per-view registry, controller and scope APIs; migrate to reactive `ScreenSizeMetrics` and use `layoutSize` for available layout dimensions.
- Use `ScreenSizeAdapter.contextMenuBuilder` for scaled Flutter text menus. Web applications must explicitly await browser-menu opt-in; see the migration and integration sections in both READMEs.
- Keep Flutter 3.29.0 / Dart 3.7.0 as the minimum supported SDK versions.
- **Known limitations:** iOS UIKit caret/selection rectangles do not correctly follow non-identity scaling, and native RTL caret edges can be wrong at scale 1 on official Flutter 3.29.0 and 3.47.7. This release does not fix those SDK paths or certify physical-device/real-IME behavior. The Flutter menu builder does not repair native input geometry.
- Add a reproducible iOS UIKit input-geometry regression gate using an isolated copy of the current source and an unmodified official SDK. Recompute verdicts independently and reject missing/duplicate cases, stale text, invalid geometry and mismatched engines.
- Characterize the public TextInputControl extension point on Flutter 3.29.0 and current stable; document why it cannot transparently repair native geometry while retaining the system keyboard. The two known iOS native-input defects remain unresolved; this is not a runtime compatibility fix.

## [2.0.0-dev.2] - 2026-10-16

- Track right-click hits relative to the source editor during parent paint movement; recapture the hit when reopening, including in nested Overlays.
- Dismiss menus and reject captured callbacks for hidden SliverOffstage/SliverOpacity sources and slivers with no visible paint geometry.
- Forward disabled focused-menu shortcut attempts through the source application's ActionDispatcher, retaining its enable decision and feedback without executing disabled Actions by default.
- Document awaited Web menu policy changes in both directions and distinguish browser-owned popups from Flutter toolbars; regress repeated secondary gestures with standard/package builders on both supported SDKs.
- Dispatch focused-menu editing commands once through the editor's application ActionDispatcher, preserving the resolved Action, context and key-event result.
- Reject non-finite projected selection/caret geometry and secondary-click anchors before toolbar layout, including invalid results from finite perspective transforms. Convert secondary clicks through the Overlay's XY plane so valid zero-Z transforms above the Overlay retain their coordinates.
- Align the documented local iOS simulator check with CI's config-only and host-architecture build commands, retaining Flutter 3.29.0 support on newer Xcodes.
- Preserve Action key-consumption rules while menu buttons own focus; forward Escape dismissal without changing the selection.
- Dismiss menus for collapsed paint transforms while retaining valid planar transforms, including zero Z scale.
- Revalidate default menu paste after clipboard access to avoid editing a removed or replaced target; preserve formatters, editing callbacks and application paste overrides, with VM/Chrome regressions.
- Document Flutter 3.29.0 Web accessibility text synchronization under clipped zero-scale fields, its stock-Flutter reproduction, and the verified unfocus-before-hide integration workaround.
- Preserve the intended selection when focus-driven select-all commits or clears composing; do not revive stale composition.
- Invalidate selection menus for hidden sources and runtime editing-capability changes, recheck captured callbacks, and forward focused-menu editing commands through the editor's Actions scope.
- Keep public asset density consistent with root MediaQuery overrides and actual image configuration.
- Retain Flutter 3.29.0 support with an explicit-engine UIScene iOS runner and minimum/current Apple build gates.
- Require an authenticated startup success receipt and clean exit for packaged macOS smoke checks; propagate Flutter/async errors and cover failure, timeout and reporting races.

- Keep selection restoration notifications consistent with `EditableText.onSelectionChanged`, including focus return, menu closure and application updates made inside the callback.
- Detect glyph and caret movement inside fixed-size editors on older SDKs, sharing the menu's anchor calculation with geometry invalidation. Add VM and Chrome regressions for local font changes and callback consistency.
- Align contributing instructions with CI: run analysis and behavior tests on both supported SDKs, but format only with the current stable SDK.
- Support Flutter 3.29.0 / Dart 3.7.0. On SDKs without passive frame callbacks, correct menu paint movement in the next frame while allowing idle menus to settle; retain same-frame tracking on newer SDKs.
- Preserve application selection updates during menu focus changes by observing actual focus-triggered select-all updates and rejecting stale restoration revisions.
- Convert display corner radii into layout units on SDKs that expose them, retaining compatibility with older SDKs through compile-time fallbacks.
- Document closing an open Flutter menu before restoring browser menus, with an analyzed runtime-switch fixture and Chrome regression.
- Preserve the selection and caret when focus returns from a selection menu to the editor, including Shift+Tab. Add editing regressions so Backspace only deletes the selected text or preceding character.
- Keep selection-menu buttons in the editor's focus tree so Web accessibility focus does not dismiss the menu before activation. Preserve the selected range and post-paste caret across focus changes; add semantic focus/activation and cleanup regressions.
- Keep open Flutter selection menus aligned during ancestor scrolling and parent paint translations, refreshing geometry on existing frames without driving idle frames. Add first-frame movement and callback cleanup regressions.
- Document application-level Web menu opt-in with an awaited startup example. Add Chrome widget tests for default browser gating and the opt-in fixture to both SDK CI jobs.
- Add `ScreenSizeAdapter.contextMenuBuilder` for editable widgets. Preserve default editing actions while converting normalized glyph/caret bounds and secondary clicks into the actual Overlay's coordinates, fixing Flutter menu placement under scaling and RTL without SDK changes.
- Retain default ListView/NestedScrollView wheel behavior: scroll offsets use layout units and visible movement follows the app scale. Replace the former fixed-visible-distance expectations with regression checks; retain seven separate default-SDK menu diagnostics.
- **BREAKING:** Rename `ScreenSizeMetrics.designSize` to `layoutSize`, distinguishing available layout from `config.designSize`. No compatibility alias is retained.
- Validate native view dimensions, final scale, root-transform invertibility, layout dimensions and asset DPR. Invalid or unrepresentable results throw `ArgumentError` before layout; zero-sized views temporarily use native scale 1.
- Apply bounds before rejecting ratio overflow/underflow so representable clamped results remain usable. Disabled adapters bypass scaling calculations while still validating configuration.
- Simplify both READMEs around root mounting, runtime updates and size reads; clarify Web defaults and retain SDK compatibility limits. Correct the license label to Apache 2.0.

## [2.0.0-dev.1] - 2026-09-08

- **BREAKING:** Adopt a root viewport transform with standard Flutter bindings and native RenderView DPR. Remove the custom binding, per-view registry, controller, scope and test-environment APIs.
- Expose `ScreenSizeAdapter(config, enabled, child)` and reactive `ScreenSizeMetrics`. Configure one adapter per host-created View, above the entire app; rebuild parent state for runtime changes.
- Preserve child state through identity-scale transitions. Keep native gesture thresholds, while layout, insets and image density follow the design viewport.
- Replace the example with a single adapted/native comparison page: fixed geometry, text, counter, input and dialog, with draft/apply settings for four scale bases, three reference designs and fixed/follow-window design orientation.
- Replace binding-specific tests with production-widget layout, hit-test, lifecycle, overlay and example tests. Retain separate failing SDK acceptance gates.
- Native iOS text geometry, forced system-menu anchors and scale-independent wheel distance remain unresolved SDK compatibility gates. This development version is not a native-input fix or a Windows multi-window certification.
- Clarify installation of the explicit prerelease, migration from the published 1.0.0 positional-config API, and the difference between reference design size and available layout metrics.
- Known package limitation: extreme finite scale bounds can overflow derived layout dimensions or image DPR; result validation remains incomplete.

## [1.0.0] - 2026-07-15

> **BREAKING:** This release uses the config-first, binding-level API.
> The preceding version listed on pub.dev is `0.3.0`; older development notes
> are retained below as historical context.

### Added
- `ScreenSizeAdapterConfig` is the complete, per-view configuration object for
  design size, scale axis, desktop behavior, and scale bounds.
- Experimental per-view registry APIs for host-created secondary views:
  `attachView`, `updateView`,
  `detachView`, `resetView`, `scaleForView`, and `configForView` operate on
  `FlutterView` instances.
- `ScaleAxis` (`width`, `height`, `shorter`, `longer`) selects the scale
  calculation strategy.
- `ScreenSizeAdapterScope` supplies corrected `MediaQuery` data for explicit
  non-primary `View` subtrees. The default `runApp` view is wrapped
  automatically.
- `ScreenSizeAdapter.originSizeOf(context)` exposes the unscaled native logical
  size for responsive breakpoints.
- `ScreenSizeAdapter.setDesignSize`, `reset`, `scaleOf`, and `computeScale`
  provide context-based runtime controls and testable scale math.
- `ScreenSizeTestEnvironment` supports widget tests that cannot install the
  production binding at the MediaQuery-only fidelity level.
- `ScreenSizeTestViewport` additionally gives a wrapped test subtree tight
  adapted layout constraints without claiming `RenderView`, root hit-testing,
  or production pointer-converter fidelity.
- `ScreenSizeWidgetsFlutterBinding.instance` is the typed binding accessor for
  integration code.

### Changed
- **BREAKING:** `ScreenSizeWidgetsFlutterBinding.ensureInitialized` now takes
  one `ScreenSizeAdapterConfig` instead of a design size plus compatibility
  parameters.
- **BREAKING:** `attachView` and `updateView` now take a complete
  `ScreenSizeAdapterConfig`; public view inspection uses `FlutterView` rather
  than raw view IDs.
- **BREAKING:** Adaptation is performed through each view's
  `ViewConfiguration.devicePixelRatio`, so widgets use plain design-unit
  numbers.
- **BREAKING:** Removed the old widget-wrapper/singleton model, including
  `ScreenSizeWidget`, `ScreenSizeHelper`, `DesignSizeInheritedWidget`,
  `ScreenSizeTextScaleMode`, and `ScreenSizeAdapter.of` / `maybeOf`.
- **BREAKING:** Removed bare-number and geometry extensions such as `.dp`,
  `.sp`, `.sw`, `.w`, `.r`, `verticalSpace`, and `horizontalSpace`.
- `ScreenSizeAdapterConfig.maxScale` now defaults to `null`; pass an explicit
  cap when an application needs one. `copyWith` can clear nullable scale bounds
  with `clearMinScale` and `clearMaxScale`.
- `ScaleAxis.width` no longer swaps axes implicitly in landscape; choose
  `ScaleAxis.shorter` when aspect-safe scaling is required.
- Minimum supported Flutter is now `3.29.2`.
- The stable support boundary is the implicit-view `runApp` path. Same-engine
  secondary-view registration and scoping remain experimental and require
  host-level verification with `tool/verification/desktop_multi_view.md`.
- Automatic registration now targets only `PlatformDispatcher.implicitView`.
  When no implicit view exists, every host-created view requires explicit
  `attachView` registration.

### Fixed
- `MediaQuery` now consistently follows
  `MediaQuery.size = originSize / scale` and scales device pixel ratio,
  padding, view padding, view insets, and system gesture insets. Without
  clamping only the selected axis aligns with the design size; scale bounds can
  make neither dimension align.
- Pointer packets use the registered view's effective device pixel ratio.
- Gesture touch slop and display-feature bounds use the same design-unit
  coordinate system as pointer events and layout.
- `ScreenSizeAdapter.reset` clears scale bounds so it always restores native
  `1.0` scaling.
- Runtime updates that cross `scale == 1.0` preserve the wrapped application
  subtree instead of recreating its state.
- The copy-paste orientation example now rejects stale callbacks and equivalent
  design-size updates instead of sending a redundant metrics notification.
- The example's automatic design-size swap now follows viewport orientation
  even when its controls are inside a vertical scroller.
- Invalid design sizes and scale bounds, including non-finite values and a
  `minScale` greater than `maxScale`, fail fast before registry updates.
- README initialization order, coordinate wording, and strictly verified Dart
  snippets now match the runtime contract.

### Migration
- Replace `ensureInitialized(size, config: ...)` with
  `ensureInitialized(ScreenSizeAdapterConfig(...))`.
- Replace `attachView` and `updateView` parameter lists with
  `config: ScreenSizeAdapterConfig(...)`; use `current.copyWith(...)` for a
  replacement configuration.
- Replace `scaleForViewId(viewId)` and `configForViewId(viewId)` with
  `scaleForView(view)` and `configForView(view)`.
- Replace extension-based sizing with plain values or standard Flutter APIs:
  `100.dp` becomes `100`, `14.sp` becomes `14`, and `0.5.sw` becomes
  `MediaQuery.sizeOf(context).width * 0.5`.
- Use `ScreenSizeAdapter.scaleOf(context)` for scale reads. Use
  `ScreenSizeAdapterScope` around manually mounted non-primary views.
- In `testWidgets`, use `ScreenSizeTestEnvironment` for MediaQuery-only checks
  or `ScreenSizeTestViewport` when assertions also depend on adapted layout
  constraints; neither installs the production binding.

## [0.3.0] - 2026-07-15

- Published config-first, binding-level adaptation with per-view configuration
  and design-unit layout.

## 0.2.0 - 2026-04-15

### Changed
- Improved the example app with runtime design-size controls and scale-bound
  information.
- Raised the minimum Flutter requirement to `3.16.0` for `textScaler` support.

## 0.1.0 - 2026-02-09

### Added
- Added `ScreenSizeAdapterConfig` and `ScreenSizeTextScaleMode` for `.sp`
  behavior control.
- Added `ScreenSizeAdapter.setDesignSize(context, size)` and
  `ScreenSizeAdapter.reset(context)` for runtime relayout-safe updates.
- Added `ScreenSizeHelper.initializeForTest(...)` for deterministic test setup.
- Added package and example smoke tests for adapter behavior.
- Added a CI workflow for static analysis and tests.

### Changed
- `ScreenSizeWidgetsFlutterBinding.ensureInitialized` supports optional config.
- Replaced `dart:io` platform detection with Flutter platform APIs.
- Updated Chinese and English README usage and FAQ sections.
- Mobile scaling remains enabled by default; desktop scaling is disabled by
  default.

### Fixed
- Fixed desktop scale recalculation after metrics changes.
- Fixed test documentation that recommended an initialization path which throws
  at runtime.

## 0.0.1 - 2025-11-13

### Added
- Initial release with design-size screen adaptation, responsive extension
  methods, cross-platform support, and Chinese and English documentation.

[2.0.0-dev.1]: https://pub.dev/packages/screen_size_adapter/versions/2.0.0-dev.1
[1.0.0]: https://pub.dev/packages/screen_size_adapter/versions/1.0.0
[0.3.0]: https://pub.dev/packages/screen_size_adapter/versions/0.3.0
