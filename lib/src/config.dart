import 'dart:ui' show Size;

import 'internal/config_validation.dart';

/// Which axis the adapter uses to derive the scale factor.
enum ScaleAxis {
  /// scale = origin.width / design.width, applied unconditionally regardless
  /// of orientation. Use `ScaleAxis.shorter` to fit the whole reference canvas.
  width,

  /// scale = origin.height / design.height.
  height,

  /// scale = min(origin.w / design.w, origin.h / design.h).
  /// Chooses the smaller width/height ratio. Every axis scales uniformly.
  shorter,

  /// scale = max(origin.w / design.w, origin.h / design.h).
  longer,
}

/// Runtime configuration for [screen_size_adapter].
class ScreenSizeAdapterConfig {
  /// Design canvas the app was authored against. Plain numbers in widget code
  /// are interpreted in these units inside the root adapter.
  final Size designSize;

  /// Which axis the adapter uses to derive the scale. See [ScaleAxis].
  final ScaleAxis scaleAxis;

  /// Whether desktop platforms (Windows/macOS/Linux) apply scaling at all.
  /// Defaults to false: desktop windows use their native logical size.
  /// Web always participates in scaling, including desktop browsers.
  final bool enableDesktopScaling;

  /// Upper bound for the computed scale factor. `null` = unlimited.
  final double? maxScale;

  /// Lower bound for the computed scale factor. `null` = no floor.
  final double? minScale;

  const ScreenSizeAdapterConfig({
    required this.designSize,
    this.scaleAxis = ScaleAxis.width,
    this.enableDesktopScaling = false,
    this.maxScale,
    this.minScale,
  });

  ScreenSizeAdapterConfig copyWith({
    Size? designSize,
    ScaleAxis? scaleAxis,
    bool? enableDesktopScaling,
    double? maxScale,
    double? minScale,
    bool clearMaxScale = false,
    bool clearMinScale = false,
  }) {
    if (clearMaxScale && maxScale != null) {
      throw ArgumentError.value(
        maxScale,
        'maxScale',
        'cannot be provided when clearMaxScale is true',
      );
    }
    if (clearMinScale && minScale != null) {
      throw ArgumentError.value(
        minScale,
        'minScale',
        'cannot be provided when clearMinScale is true',
      );
    }
    final nextDesignSize = designSize ?? this.designSize;
    final nextMaxScale = clearMaxScale ? null : maxScale ?? this.maxScale;
    final nextMinScale = clearMinScale ? null : minScale ?? this.minScale;
    validateConfigValues(
      designSize: nextDesignSize,
      minScale: nextMinScale,
      maxScale: nextMaxScale,
    );

    return ScreenSizeAdapterConfig(
      designSize: nextDesignSize,
      scaleAxis: scaleAxis ?? this.scaleAxis,
      enableDesktopScaling: enableDesktopScaling ?? this.enableDesktopScaling,
      maxScale: nextMaxScale,
      minScale: nextMinScale,
    );
  }
}
