import 'package:flutter/widgets.dart';
import '../config.dart';
import 'config_validation.dart';
import 'viewport_validation.dart';

double computeScale({
  required Size origin,
  required ScreenSizeAdapterConfig config,
  required bool isDesktop,
}) {
  validateConfigValues(
    designSize: config.designSize,
    minScale: config.minScale,
    maxScale: config.maxScale,
  );
  validateOriginSize(origin);

  final shouldApply = !isDesktop || config.enableDesktopScaling;
  if (!shouldApply || origin.isEmpty) return 1.0;

  final widthScale = origin.width / config.designSize.width;
  final heightScale = origin.height / config.designSize.height;

  final raw = switch (config.scaleAxis) {
    ScaleAxis.width => widthScale,
    ScaleAxis.height => heightScale,
    ScaleAxis.shorter => widthScale < heightScale ? widthScale : heightScale,
    ScaleAxis.longer => widthScale > heightScale ? widthScale : heightScale,
  };

  var s = raw;
  if (config.minScale != null && s < config.minScale!) s = config.minScale!;
  if (config.maxScale != null && s > config.maxScale!) s = config.maxScale!;
  validatedLayoutSize(origin: origin, scale: s);
  return s;
}
