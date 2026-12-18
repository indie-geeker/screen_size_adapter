import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show BrowserContextMenu;

// snippet:web-context-menu-restore:start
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
// snippet:web-context-menu-restore:end
