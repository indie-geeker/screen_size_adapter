# screen_size_adapter

English | [简体中文](README_ZH.md)

Author Flutter pages in design units and scale the complete app uniformly at its root. Use ordinary numbers in layout code with the standard Flutter binding.

Requires **Flutter 3.29.0+ / Dart 3.7.0+**. **2.0.0** retains known iOS native-input limitations described below; native text input still needs device acceptance.

## Install and get started

Add the package to your app's `pubspec.yaml`:

```yaml
dependencies:
  screen_size_adapter: ^2.0.0
```

Run `flutter pub get`. To evaluate local changes instead, use a path dependency such as `screen_size_adapter: {path: ../screen_size_adapter}`, adjusting the path to the repository location.

<!-- snippet:quick-start -->
```dart
import 'package:flutter/material.dart';
import 'package:screen_size_adapter/screen_size_adapter.dart';

void main() {
  runApp(
    const ScreenSizeAdapter(
      config: ScreenSizeAdapterConfig(designSize: Size(375, 812)),
      child: MaterialApp(
        home: Scaffold(body: Center(child: SizedBox(width: 280, height: 64))),
      ),
    ),
  );
}
```
<!-- /snippet:quick-start -->

Follow three rules:

- Mount one adapter per `FlutterView`, around the entire `MaterialApp` / `CupertinoApp`.
- Use design-unit numbers directly, such as `width: 280` and `fontSize: 16`.
- Rebuild the same adapter for runtime changes, retaining its Key and tree position.

Mount at the app root; MaterialApp.builder, pages, SafeArea and partial containers are unsuitable locations. Use ordinary `WidgetsFlutterBinding.ensureInitialized()` when startup plugins require initialization.

## Configuration

| Parameter | Behavior |
| --- | --- |
| `designSize` | Reference design dimensions; finite and positive |
| `scaleAxis` | Defaults to `ScaleAxis.width`; `ScaleAxis.height` uses height; `ScaleAxis.shorter` takes the smaller ratio; `ScaleAxis.longer` takes the larger ratio |
| `minScale` / `maxScale` | Optional finite positive bounds; lower bound must not exceed upper bound |
| `enableDesktopScaling` | Defaults to false on native Windows/macOS/Linux; Web scales by default, including desktop browsers |
| Widget `enabled` | Defaults to true; false uses native layout at scale 1, bypassing bounds |

The default scale is window width / design width. A 430 × 860 window with a 375 × 812 design uses scale about 1.147 and layout size 375 × 750. A 280-unit box displays at about 321.1 native logical pixels.

Both axes use the same scale. The design is a scale reference, not a forced page aspect ratio. Width scaling does not automatically swap portrait and landscape designs; the app owns orientation choices and tablet/desktop breakpoint layouts.

Bounds are applied before validating the final result. Invalid window dimensions or unrepresentable scale, layout dimensions or asset DPR throw `ArgumentError`. A view with either dimension zero temporarily uses scale 1 during startup.

## Runtime changes

Own config and enabled state in a parent and rebuild the adapter. Navigation, text and focus can be retained:

<!-- snippet:runtime-updates -->
```dart
class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  bool adapted = true;

  @override
  Widget build(BuildContext context) => ScreenSizeAdapter(
    enabled: adapted,
    config: const ScreenSizeAdapterConfig(designSize: Size(375, 812)),
    child: MaterialApp(
      home: Scaffold(
        body: Center(
          child: Switch(
            value: adapted,
            onChanged: (value) => setState(() => adapted = value),
          ),
        ),
      ),
    ),
  );
}
```
<!-- /snippet:runtime-updates -->

Update config with `config.copyWith(...)`; use `clearMinScale: true` / `clearMaxScale: true` to remove bounds. `ScreenSizeAdapter.computeScale` provides a pure calculation.

## Read sizes

<!-- snippet:read-metrics -->
```dart
class MetricsLabel extends StatelessWidget {
  const MetricsLabel({super.key});

  @override
  Widget build(BuildContext context) {
    final metrics = ScreenSizeAdapter.of(context);
    return Text(
      'Window: ${metrics.originSize}, '
      'layout: ${metrics.layoutSize}, scale: ${metrics.scale}',
    );
  }
}
```
<!-- /snippet:read-metrics -->

`ScreenSizeAdapter.of(context)` subscribes to metrics changes and requires a context inside the adapter.

- `config.designSize`: the reference design.
- `metrics.originSize`: native logical window size, suitable for responsive breakpoints.
- `metrics.layoutSize`: available layout size, equal to `originSize / scale` and the subtree's `MediaQuery.sizeOf(context)`.

Layout, safe areas, keyboard insets and display corner radii (when exposed by the SDK) use design units. Asset DPR is the incoming root `MediaQuery.devicePixelRatio` × scale. `metrics.nativeDpr` reports that incoming density, including an application override; `metrics.assetDpr`, the subtree MediaQuery and image configuration agree. The physical `FlutterView.devicePixelRatio` is unchanged. User text scaling is preserved. `localToGlobal` and global pointer positions use native logical coordinates; Flutter converts ordinary touch coordinates automatically.

## Text menus and scrolling

On native platforms, set one property on `TextField`, `CupertinoTextField`, `EditableText` or `SelectableText` to use a Flutter selection menu with corrected scale and RTL placement. On Web, also complete the opt-in below:

<!-- snippet:context-menu -->
```dart
class EditableSample extends StatelessWidget {
  const EditableSample({super.key});

  @override
  Widget build(BuildContext context) =>
      const TextField(contextMenuBuilder: ScreenSizeAdapter.contextMenuBuilder);
}
```
<!-- /snippet:context-menu -->

The builder retains Flutter's default editing actions and secondary-click placement. It converts selected glyph or caret bounds into the actual Overlay's coordinates, including internal scrolling, ancestor scrolling, parent translations and scale changes. SDKs supporting passive frame callbacks refresh geometry in the same frame. Older SDKs, including Flutter 3.29.0, detect movement after painting and correct it in the next frame. Idle menus do not drive new frames. It also works without an adapter. On iOS it uses a Flutter menu. No SDK changes are needed.

**Web opt-in:** the browser's context menu is enabled by default, so Flutter does not invoke this builder. To use Flutter menus, initialize the standard binding and await `BrowserContextMenu.disableContextMenu()` before `runApp`:

<!-- snippet:web-context-menu -->
```dart
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show BrowserContextMenu;
import 'package:screen_size_adapter/screen_size_adapter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    await BrowserContextMenu.disableContextMenu();
  }
  runApp(
    const ScreenSizeAdapter(
      config: ScreenSizeAdapterConfig(designSize: Size(375, 812)),
      child: MaterialApp(
        home: Scaffold(
          body: TextField(
            contextMenuBuilder: ScreenSizeAdapter.contextMenuBuilder,
          ),
        ),
      ),
    ),
  );
}
```
<!-- /snippet:web-context-menu -->

This is an application-wide choice, not a per-field setting. The adapter never changes it automatically. Keep the browser default by omitting the call; the Flutter builder then remains inactive. Guard browser menu calls with `kIsWeb`.

Enabling browser menus affects subsequent events; it does not dismiss an already-open Flutter menu. When switching at runtime, close the current menu before awaiting browser-menu restoration:

<!-- snippet:web-context-menu-restore -->
```dart
Future<void> restoreBrowserContextMenu() async {
  if (kIsWeb) {
    ContextMenuController.removeAny();
    await BrowserContextMenu.enableContextMenu();
  }
}

Future<void> restoreFlutterContextMenu() async {
  if (kIsWeb) {
    ContextMenuController.removeAny();
    await BrowserContextMenu.disableContextMenu();
  }
}
```
<!-- /snippet:web-context-menu-restore -->

For a specific editor, `editableTextState.hideToolbar()` can also close its toolbar. Dismiss any browser-native popup first (for example, with Escape), then await `restoreFlutterContextMenu()` before a new right-click gesture. The functions change application policy; they do not close a browser-owned popup or replay the click that opened it.

A right-click menu retains its hit relative to the source editor and follows ancestor paint movement. Each newly opened menu captures its own hit, including another click at the same screen position.

With Web accessibility enabled, menu buttons stay in the editor's focus tree, supporting focus before activation while preserving the selection and the caret after paste. Pasting remains subject to the browser's clipboard permission prompt. Focus-driven selection correction also handles an active composing range: it preserves the intended selection while respecting the SDK's composing commit or clear, without reviving stale composition.

A hidden source (`Offstage`/`SliverOffstage`, an inactive `IndexedStack` child, zero painted opacity including `SliverOpacity`, an unpainted sliver, or a collapsed paint transform such as scale zero) cannot leave an actionable menu. Non-finite projected glyph/caret bounds or secondary-click anchors are also rejected before toolbar layout, including when a finite perspective matrix produces them. Changing `enableInteractiveSelection` to false closes the menu; `readOnly` and `obscureText` changes refresh its actions, including on Flutter 3.29.0. Old SDKs may require the next frame to reflect these changes. Captured callbacks recheck current capabilities before acting.

When a menu button owns focus, framework copy/cut/paste/select-all commands retain the editor's application Action overrides and key-consumption rules. A custom application `ActionDispatcher` receives each command once, with the resolved editor Action and its context. Disabled source Actions also reach that dispatcher for its enable decision and application feedback; the default dispatcher leaves them unhandled and does not execute them. Shortcuts retain the `invokeActionIfEnabled` entry; public `Actions.invoke` retains `invokeAction`, including when the dispatcher only surrounds the input field. Escape closes the menu and returns focus without changing the selection. Browser and macOS shortcuts that Flutter forwards to the platform still require native/browser acceptance.

Default paste from this menu, including framework paste commands while its buttons own focus, rechecks the editor after reading the clipboard. It cancels if the editor was removed, its controller was replaced, or it no longer allows the action. Successful paste still uses Flutter's formatters, editing callbacks and caret handling. Application paste overrides keep control of their own behavior; delegating to `callingAction` uses this guarded default. Paste while the editor itself owns focus and platform-native paste retain the SDK's behavior and are outside this guard.

Flutter 3.29.0 Web has an additional accessibility boundary: under `ClipRect`, hiding a focused field with scale zero and revealing it can clear its text through DOM input synchronization. This also reproduces with stock Flutter widgets and no adapter or package menu. A focused field hidden and revealed through `SliverOffstage` in `CustomScrollView` can also lose text on both Flutter 3.29.0 and 3.47.4, including with the standard SDK menu. Before hiding such a field, the application should call its `focusNode.unfocus()`; reveal it before requesting focus again. This preserves text in the verified Chrome scenario. Closing the menu alone does not cancel the editor's native input connection.

Scrolling keeps Flutter's default behavior: a wheel delta of 60 moves the scroll offset by 60 layout units, displaying a movement of 120 native logical pixels at scale 2. This is intentional whole-app scaling. ListView and NestedScrollView need no replacement or extra configuration.

## Example and compatibility

Run `flutter pub get` and `flutter run` in the repository's `example` directory. Toggle adaptation, change the reference design, and check geometry, input and dialogs on the same page. See the [example guide](example/README.md).

- **Text selection and menus:** use the builder above for Flutter menus. It does not change SDK anchor getters, system menus or native caret/selection/composing geometry.
- **Native behavior:** device IME, accessibility, platform views and Windows multi-window require separate acceptance.

Known iOS native-input limitations remain on official Flutter 3.29.0 and 3.47.7: UIKit caret/selection rectangles do not follow non-identity scaling, and RTL caret edges can be wrong even at scale 1. The Flutter menu builder does not repair these native APIs. A reproducible read-only UIKit regression gate and its exact scope are described in the [verification guide](tool/verification/README.md#reproducible-ios-native-input-checks). A custom `TextInputControl` is not a transparent native-input wrapper and can remove the next field's system keyboard.

The builder and default wheel contract have package regression tests. Seven separate default-SDK menu diagnostics still fail on unmodified Flutter 3.47.4; those paths are not repaired by this builder. See [verification](tool/verification/README.md) and [Contributing](CONTRIBUTING.md) for the support boundary.

<details>
<summary>Widget test example</summary>

<!-- snippet:widget-test -->
```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_size_adapter/screen_size_adapter.dart';

void main() {
  testWidgets('design layout uses the real test view', (tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(1500, 1624);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ScreenSizeAdapter(
        config: const ScreenSizeAdapterConfig(
          designSize: Size(375, 812),
          enableDesktopScaling: true,
        ),
        child: Builder(
          builder: (context) {
            expect(ScreenSizeAdapter.scaleOf(context), 2);
            expect(MediaQuery.sizeOf(context), const Size(375, 406));
            return const SizedBox();
          },
        ),
      ),
    );
  });
}
```
<!-- /snippet:widget-test -->

</details>

[Changelog](CHANGELOG.md) · [Apache License 2.0](LICENSE)
