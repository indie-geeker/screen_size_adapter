// snippet:web-context-menu:start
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
// snippet:web-context-menu:end
