import 'package:flutter/scheduler.dart';

/// A scheduler that can observe an existing frame without requesting a new one.
typedef PassiveFrameScheduler =
    int Function(
      FrameCallback callback, {
      bool rescheduling,
      bool scheduleNewFrame,
    });

/// Older SDK tear-offs lack the optional named parameter. Checking the function
/// signature keeps the call statically typed without requiring that SDK member.
PassiveFrameScheduler? passiveFrameScheduler(Object scheduleFrameCallback) =>
    scheduleFrameCallback is PassiveFrameScheduler
        ? scheduleFrameCallback
        : null;
