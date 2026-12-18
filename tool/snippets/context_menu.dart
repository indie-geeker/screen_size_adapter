import 'package:flutter/material.dart';
import 'package:screen_size_adapter/screen_size_adapter.dart';

// snippet:context-menu:start
class EditableSample extends StatelessWidget {
  const EditableSample({super.key});

  @override
  Widget build(BuildContext context) =>
      const TextField(contextMenuBuilder: ScreenSizeAdapter.contextMenuBuilder);
}
// snippet:context-menu:end
