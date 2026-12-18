import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// The focus-selection policy before EditableText exposed selectAllOnFocus.
/// Newer SDK instance members take precedence over this extension.
extension EditableTextSelectAllOnFocusFallback on EditableText {
  bool get selectAllOnFocus =>
      kIsWeb ||
      switch (defaultTargetPlatform) {
        TargetPlatform.linux ||
        TargetPlatform.macOS ||
        TargetPlatform.windows => true,
        TargetPlatform.android ||
        TargetPlatform.iOS ||
        TargetPlatform.fuchsia => false,
      };
}
