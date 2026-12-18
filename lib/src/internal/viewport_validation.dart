import 'dart:ui' show Size;

void validateOriginSize(Size origin) {
  if (!origin.width.isFinite ||
      !origin.height.isFinite ||
      origin.width < 0 ||
      origin.height < 0) {
    throw ArgumentError.value(
      origin,
      'origin',
      'must have finite non-negative width and height',
    );
  }
}

void validateScale(double scale) {
  if (!scale.isFinite || scale <= 0) {
    throw ArgumentError.value(scale, 'scale', 'must be finite and positive');
  }
  // Matrix inversion for hit testing uses the uniform 2D scale determinant.
  final determinant = scale * scale;
  if (!determinant.isFinite ||
      determinant <= 0 ||
      !(1 / determinant).isFinite) {
    throw ArgumentError.value(
      scale,
      'scale',
      'must produce a finite, invertible root transform',
    );
  }
}

Size validatedLayoutSize({required Size origin, required double scale}) {
  validateOriginSize(origin);
  validateScale(scale);
  final layout = origin / scale;
  if (!layout.width.isFinite ||
      !layout.height.isFinite ||
      (origin.width > 0 && layout.width <= 0) ||
      (origin.height > 0 && layout.height <= 0)) {
    throw ArgumentError.value(
      scale,
      'scale',
      'must preserve finite, positive layout dimensions for non-zero view dimensions',
    );
  }
  return layout;
}

double validatedAssetDpr({required double nativeDpr, required double scale}) {
  if (!nativeDpr.isFinite || nativeDpr <= 0) {
    throw ArgumentError.value(
      nativeDpr,
      'nativeDpr',
      'must be finite and positive',
    );
  }
  validateScale(scale);
  final assetDpr = nativeDpr * scale;
  if (!assetDpr.isFinite || assetDpr <= 0) {
    throw ArgumentError.value(
      scale,
      'scale',
      'must preserve a finite, positive asset DPR',
    );
  }
  return assetDpr;
}
