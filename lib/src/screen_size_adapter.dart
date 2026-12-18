import 'package:flutter/widgets.dart';

import 'config.dart';
import 'internal/compute_scale.dart' as sizing;
import 'internal/config_validation.dart';
import 'internal/platform_detection.dart';
import 'internal/scale_media_query.dart';
import 'internal/selection_context_menu.dart';
import 'screen_size_metrics.dart';

/// Lays out a complete app in design units using a root rendering transform.
///
/// Mount once below each [View], above MaterialApp/Navigator/Overlay. This
/// widget keeps the standard binding, native RenderView DPR and pointer
/// dispatcher. MediaQuery.size = originSize / scale; the configured design
/// size is a scale reference, not a forced aspect ratio.
///
/// Change [config] or [enabled] by rebuilding this same widget. The child tree
/// stays mounted when crossing scale 1, preserving navigation and input state.
/// Default wheel distances follow the rendering scale. Use [contextMenuBuilder]
/// on editable widgets for Flutter menus with corrected selection geometry.
/// Native text geometry and default SDK menus still require separate acceptance.
class ScreenSizeAdapter extends StatelessWidget {
  const ScreenSizeAdapter({
    super.key,
    required this.config,
    required this.child,
    this.enabled = true,
  });

  final ScreenSizeAdapterConfig config;
  final Widget child;

  /// Uses native layout and MediaQuery metrics when false, regardless of clamps.
  final bool enabled;

  /// Calculates scale after bounds, validating the reference, view and layout.
  /// An empty view uses 1. Invalid or unrepresentable results throw [ArgumentError].
  static double computeScale({
    required Size origin,
    required ScreenSizeAdapterConfig config,
    required bool isDesktop,
  }) =>
      sizing.computeScale(origin: origin, config: config, isDesktop: isDesktop);

  /// Subscribes to the enclosing adapter's current view metrics.
  static ScreenSizeMetrics of(BuildContext context) =>
      ScreenSizeMetrics.of(context);

  /// A Flutter selection menu with anchors in the actual Overlay's coordinates.
  ///
  /// Assign to an editable widget's `contextMenuBuilder`. Default editing
  /// actions are retained, including clipboard state and secondary-click
  /// placement. Works with or without an adapter and in Material/Cupertino apps.
  /// Right-click anchors follow the editor's current paint transform. Hidden
  /// box/sliver sources cannot retain actionable menus or captured callbacks.
  /// Non-finite projected anchors close the menu. Focused-menu editing commands
  /// use the editor's application ActionDispatcher once, preserving its context.
  /// Disabled Actions still enter its invokeActionIfEnabled decision.
  /// Default menu paste rechecks the editor/controller after clipboard access;
  /// application Action overrides retain control of their own behavior.
  /// On Web, first await `BrowserContextMenu.disableContextMenu()` at app startup
  /// to opt into Flutter menus; the adapter preserves browser defaults.
  /// This does not modify system menus or native caret/IME geometry.
  static Widget contextMenuBuilder(
    BuildContext context,
    EditableTextState editableTextState,
  ) => buildSelectionContextMenu(context, editableTextState);

  /// Returns 1 outside an adapter; subscribes to changes inside one.
  static double scaleOf(BuildContext context) =>
      ScreenSizeMetrics.maybeOf(context)?.scale ?? 1;

  /// Native logical view size, with reactive updates inside and outside adapters.
  static Size originSizeOf(BuildContext context) {
    final metrics = ScreenSizeMetrics.maybeOf(context);
    if (metrics != null) return metrics.originSize;
    MediaQuery.maybeOf(context);
    final view = View.of(context);
    return view.physicalSize / view.devicePixelRatio;
  }

  @override
  Widget build(BuildContext context) {
    final view = View.of(context);
    if (ScreenSizeMetrics.maybeOf(context) != null) {
      throw FlutterError(
        'Mount ScreenSizeAdapter once per FlutterView, above the complete app.',
      );
    }
    final native = MediaQuery.of(context);
    if (!enabled) {
      validateConfigValues(
        designSize: config.designSize,
        minScale: config.minScale,
        maxScale: config.maxScale,
      );
    }
    final scale =
        enabled
            ? computeScale(
              origin: native.size,
              config: config,
              isDesktop: isDesktopPlatform(),
            )
            : 1.0;
    final metrics = ScreenSizeMetrics(
      viewId: view.viewId,
      originSize: native.size,
      nativeDpr: native.devicePixelRatio,
      scale: scale,
    );
    return ScreenSizeMetricsScope(
      metrics: metrics,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (!constraints.hasBoundedWidth ||
              !constraints.hasBoundedHeight ||
              constraints.biggest != native.size) {
            throw FlutterError(
              'ScreenSizeAdapter requires the complete bounded View. '
              'Place it above MaterialApp, not inside a page, SafeArea or scrollable.',
            );
          }
          return ClipRect(
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: metrics.layoutSize.width,
              maxWidth: metrics.layoutSize.width,
              minHeight: metrics.layoutSize.height,
              maxHeight: metrics.layoutSize.height,
              child: Transform.scale(
                scale: scale,
                alignment: Alignment.topLeft,
                child: MediaQuery(
                  data: scaleMediaQueryData(native, scale),
                  child: child,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
