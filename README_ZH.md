# screen_size_adapter

[English](README.md) | 简体中文

按设计稿尺寸编写 Flutter 页面，在应用根部统一等比缩放。业务代码直接使用普通数值，无需尺寸扩展方法或自定义 binding。

需要 **Flutter 3.29.0+ / Dart 3.7.0+**。**2.0.0** 保留下文列出的 iOS 原生输入已知限制；原生文字输入仍需真机验收。

## 安装与快速开始

在应用的 `pubspec.yaml` 中添加依赖：

```yaml
dependencies:
  screen_size_adapter: ^2.0.0
```

运行 `flutter pub get`。如需验证本地改动，可改用 `screen_size_adapter: {path: ../screen_size_adapter}`，并调整为实际仓库路径。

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

接入时遵循三条规则：

- 每个 `FlutterView` 放一个适配器，包住完整 `MaterialApp` / `CupertinoApp`。
- 页面内直接写设计尺寸，如 `width: 280`、`fontSize: 16`。
- 动态切换时重建同一个适配器，保持 Key 和子树位置稳定。

适配器应位于应用根部；`MaterialApp.builder`、页面、SafeArea 和局部容器内的挂载不符合要求。启动插件需要初始化时，照常使用 `WidgetsFlutterBinding.ensureInitialized()`。

## 配置

| 参数 | 行为 |
| --- | --- |
| `designSize` | 参考设计稿宽高，必须为有限正数 |
| `scaleAxis` | 默认 `ScaleAxis.width` 按宽；`ScaleAxis.height` 按高；`ScaleAxis.shorter` 取较小比例；`ScaleAxis.longer` 取较大比例 |
| `minScale` / `maxScale` | 可选倍率上下限，必须为有限正数，且下限不大于上限 |
| `enableDesktopScaling` | 默认 false，原生 Windows/macOS/Linux 不缩放；Web 默认缩放，包括桌面浏览器 |
| `enabled`（Widget 参数） | 默认 true；false 使用原生布局和 1 倍倍率，跳过倍率上下限 |

默认倍率为窗口宽 ÷ 设计宽。例如窗口 430 × 860、设计稿 375 × 812，倍率约 1.147，实际布局为 375 × 750，宽 280 的控件显示为约 321.1 个原生逻辑像素。

X/Y 始终使用同一倍率；设计稿只用于计算倍率，不强制页面宽高比。按宽缩放不会自动交换横竖向设计稿，横屏、平板或桌面的断点布局由应用决定。

计算先应用倍率上下限，再验证最终结果。无效窗口尺寸、无法表示的倍率、布局尺寸或图片 DPR 会抛出 `ArgumentError`；启动期间任一窗口维度为零时暂用 1 倍。

## 动态切换

父组件持有配置和开关状态，更新后重建适配器，导航、文本和焦点可以保留：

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

修改配置可用 `config.copyWith(...)`；清除上下限分别传 `clearMinScale: true` / `clearMaxScale: true`。纯计算可用 `ScreenSizeAdapter.computeScale`。

## 读取尺寸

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

`ScreenSizeAdapter.of(context)` 订阅尺寸变化，必须在适配器子树内调用。

- `config.designSize`：参考设计稿。
- `metrics.originSize`：原始窗口逻辑尺寸，适合判断响应式断点。
- `metrics.layoutSize`：实际可用布局尺寸，等于 `originSize / scale`，也就是子树的 `MediaQuery.sizeOf(context)`。

布局、安全区、键盘遮挡及 SDK 提供的屏幕圆角半径使用设计单位；图片 DPR 为传入根部 `MediaQuery.devicePixelRatio` × 倍率。`metrics.nativeDpr` 表示该输入密度（包含应用覆盖值）；`metrics.assetDpr`、子树 MediaQuery 和图片配置保持一致，物理 `FlutterView.devicePixelRatio` 不变。系统文字放大偏好保留。`localToGlobal` 和全局指针位置使用原生逻辑坐标，普通触摸由 Flutter 自动换算。

## 文字菜单与滚动

原生平台在 `TextField`、`CupertinoTextField`、`EditableText` 或 `SelectableText` 上增加一个属性，即可使用修正缩放坐标和 RTL 位置的 Flutter 文字菜单。Web 还需要完成下方的显式启用步骤：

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

菜单复用 Flutter 默认编辑操作及右键定位，将选中字形或光标边界转换到实际 Overlay 坐标，包含输入框内部滚动、外层滚动、父容器平移和倍率变化。支持被动帧回调的 SDK 会在同一帧刷新位置；Flutter 3.29.0 等旧 SDK 降级为绘制后检测移动，并在下一帧修正。静止菜单不会主动产生新帧。未启用适配时也可使用；iOS 使用 Flutter 菜单。无需修改 SDK。

**Web 显式启用：** 浏览器默认菜单开启时，Flutter 不会调用上述 builder。如需 Flutter 菜单，在 `runApp` 前初始化标准 binding，并等待 `BrowserContextMenu.disableContextMenu()` 完成：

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

这是应用级设置，不能只针对单个输入框生效，适配器也不会自动修改它。如需保留浏览器默认菜单，省略该调用即可，此时 Flutter builder 不会启用。浏览器菜单调用应放在 `kIsWeb` 判断内。

重新启用浏览器菜单只影响后续事件，不会关闭已经展开的 Flutter 菜单。运行时切换应先关闭当前菜单，再等待浏览器菜单恢复：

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

针对单个输入框，也可通过 `editableTextState.hideToolbar()` 关闭它的菜单。切回 Flutter 前，先关闭浏览器原生弹出菜单（例如按 Escape），再等待 `restoreFlutterContextMenu()` 完成，然后发起一次新的右键手势。这两个函数改变应用级策略，不会关闭浏览器拥有的弹出菜单，也不会重放打开它的那次点击。

右键菜单保留点击位置相对输入框的坐标，并跟随父级绘制移动。每次重新打开菜单都会记录新的点击位置，包括再次点击同一个屏幕位置。

启用 Web 辅助功能时，菜单按钮保持在输入框的焦点树内，支持先获得焦点再执行操作，并保留原选区和粘贴后的光标位置。粘贴仍需遵循浏览器的剪贴板权限提示。焦点引起的选区修正也处理正在 composing 的文本：保留目标选区，尊重 SDK 对 composing 的提交或清除，不恢复过期输入法状态。

输入框被隐藏（`Offstage`／`SliverOffstage`、`IndexedStack` 非当前子项、包括 `SliverOpacity` 在内的零绘制透明度、未绘制的 Sliver，或倍率为零等退化绘制变换）后，菜单不可继续操作。投影后的字形、光标边界或右键锚点如果不是有限值，也会在菜单布局前被拒绝，包括由有限透视矩阵产生的无效结果。动态关闭 `enableInteractiveSelection` 会关闭菜单；修改 `readOnly`、`obscureText` 会刷新菜单能力，包括 Flutter 3.29.0。旧 SDK 可能在下一帧反映这些变化；已捕获的回调执行前也会重新检查当前能力。

菜单按钮获得焦点后，框架层的复制、剪切、粘贴和全选命令保留编辑器的应用 Action 覆盖及按键消费规则。应用自定义 `ActionDispatcher` 对每条命令只分派一次，并收到编辑器解析后的 Action 及其上下文。禁用的源 Action 也会交给该分派器判断启用状态并提供应用反馈；默认分派器不执行禁用命令，并返回未处理。快捷键保留 `invokeActionIfEnabled` 入口，公开的 `Actions.invoke` 保留 `invokeAction` 入口；分派器仅包裹输入框时也适用。Esc 关闭菜单并返回焦点，不改变选区。浏览器和 macOS 中转交给平台处理的快捷键仍需原生或浏览器验收。

本菜单的默认粘贴（包括菜单按钮持有焦点时的框架粘贴命令）会在剪贴板读取完成后重新检查编辑器。输入框已移除、controller 已替换，或当前能力不再允许操作时，取消写入；成功粘贴仍通过 Flutter 的格式化器、编辑回调和光标处理流程。应用自定义粘贴 Action 仍负责自身行为，委托给 `callingAction` 时使用这份受保护的默认实现。编辑器自身持有焦点时的粘贴及平台原生粘贴保留 SDK 行为，不在此保护范围内。

Flutter 3.29.0 Web 还有一个辅助功能边界：在 `ClipRect` 下将有焦点的输入框缩放为零再恢复，DOM 输入同步可能清空内容；不接入本适配器和菜单的标准 Flutter 控件也能复现。在 Flutter 3.29.0 和 3.47.4 中，通过 `CustomScrollView` 的 `SliverOffstage` 隐藏再恢复已聚焦输入框，也可能丢失文本，标准 SDK 菜单同样复现。应用隐藏此类输入框前，应先调用其 `focusNode.unfocus()`，显示后再请求焦点。已在真实 Chrome 中验证该方式可保留内容；仅关闭菜单不会断开编辑器的原生输入连接。

滚动保留 Flutter 默认行为：滚轮输入 60，滚动偏移增加 60 个布局单位，在 2 倍缩放下界面移动 120 个原生逻辑像素。这符合整界面缩放；ListView、NestedScrollView 无需替换或额外配置。

## 示例与兼容性

在仓库的 `example` 目录运行 `flutter pub get` 和 `flutter run`。同一页面可切换适配模式、修改设计稿，并检查尺寸、输入和弹窗，详见 [示例说明](example/README.md)。

- **文字选择与菜单**：Flutter 菜单使用上述 builder；它不会改变 SDK 默认锚点 getter、系统菜单或原生光标、选区及 composing 几何。
- **原生能力**：真机输入法、辅助功能、platform view 和 Windows 多窗口需单独验收。

官方 Flutter 3.29.0、3.47.7 上仍存在 iOS 原生输入已知限制：UIKit 光标/选区矩形未正确跟随非 1 倍缩放，RTL 光标即使在 1 倍下也可能取错字形边缘。Flutter 菜单 builder 不修复这些原生 API。[验收指南](tool/verification/README.md#reproducible-ios-native-input-checks)提供了可复跑的只读 UIKit 回归检查及其验证边界。自定义 `TextInputControl` 不是原生输入装饰器，可能使下一输入框失去系统键盘。

菜单 builder 和默认滚轮行为有库内回归测试。未修改的 Flutter 3.47.4 上，另行保留的 7 项默认 SDK 菜单诊断仍失败；这些路径不在 builder 的修复范围内。支持边界与验证方法见 [验证说明](tool/verification/README.md) 和 [贡献指南](CONTRIBUTING.md)。

<details>
<summary>Widget 测试示例</summary>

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

[变更记录](CHANGELOG.md) · [Apache License 2.0](LICENSE)
