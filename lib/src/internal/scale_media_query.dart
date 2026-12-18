import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

// New SDK instance members shadow these fallbacks; older SDKs need the import.
// ignore: unused_import
import 'media_query_compat.dart';
import 'viewport_validation.dart';

/// Apply per-view scaling to a [MediaQueryData] so that downstream widgets
/// see sizes in design units instead of native logical pixels.
///
/// Root layout uses design units; global input and gesture thresholds stay in
/// native logical units. Image density includes the render scale. User text
/// scaling and all non-geometric environment preferences are preserved.
///
/// Returns [data] unchanged when [scale] is 1.0.
MediaQueryData scaleMediaQueryData(MediaQueryData data, double scale) {
  final layoutSize = validatedLayoutSize(origin: data.size, scale: scale);
  final assetDpr = validatedAssetDpr(
    nativeDpr: data.devicePixelRatio,
    scale: scale,
  );
  if (scale == 1.0) return data;
  final scaled = data.copyWith(
    size: layoutSize,
    devicePixelRatio: assetDpr,
    // Flutter's default native selection anchor mixes local and global units
    // under ancestor scaling. Use ScreenSizeAdapter.contextMenuBuilder for
    // corrected Flutter menus; native caret/selection geometry is separate.
    supportsShowingSystemContextMenu: false,
    padding: data.padding / scale,
    viewPadding: data.viewPadding / scale,
    viewInsets: data.viewInsets / scale,
    systemGestureInsets: data.systemGestureInsets / scale,
    displayFeatures: [
      for (final feature in data.displayFeatures)
        ui.DisplayFeature(
          bounds: ui.Rect.fromLTRB(
            feature.bounds.left / scale,
            feature.bounds.top / scale,
            feature.bounds.right / scale,
            feature.bounds.bottom / scale,
          ),
          type: feature.type,
          state: feature.state,
        ),
    ],
  );
  final corners = data.displayCornerRadii;
  return corners == null
      ? scaled
      : scaled.applyDisplayCornerRadii(corners / scale);
}
