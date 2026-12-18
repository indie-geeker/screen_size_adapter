import 'package:flutter/widgets.dart';

/// Compile-time fallbacks for SDKs without display corner radius metrics.
///
/// When the SDK supplies these instance members, Dart resolves those instead
/// of the extension. Older SDKs have no corner data to convert. Keep this
/// internal so the package can retain its existing minimum Flutter version.
extension MediaQueryDisplayCornerRadiiFallback on MediaQueryData {
  BorderRadius? get displayCornerRadii => null;

  MediaQueryData applyDisplayCornerRadii(BorderRadius? radii) => this;
}
