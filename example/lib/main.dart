import 'package:flutter/material.dart';

import 'comparison_app.dart';
import 'startup_smoke.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (const bool.fromEnvironment('SCREEN_SIZE_ADAPTER_STARTUP_SMOKE')) {
    installStartupSmoke();
  }
  runApp(const ComparisonApp());
}
