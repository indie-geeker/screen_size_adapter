import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_size_adapter/src/internal/frame_callback_compat.dart';

void main() {
  test('old scheduler falls back without requesting a frame', () {
    var invoked = false;
    int oldScheduler(FrameCallback callback, {bool rescheduling = false}) {
      invoked = true;
      return 1;
    }

    expect(passiveFrameScheduler(oldScheduler), isNull);
    expect(invoked, isFalse);
  });

  test('new scheduler registers a callback without requesting a frame', () {
    bool? requestedFrame;
    FrameCallback? registered;
    int newScheduler(
      FrameCallback callback, {
      bool rescheduling = false,
      bool scheduleNewFrame = true,
    }) {
      registered = callback;
      requestedFrame = scheduleNewFrame;
      return 7;
    }

    final schedule = passiveFrameScheduler(newScheduler)!;
    void callback(Duration timestamp) {}
    expect(schedule(callback, scheduleNewFrame: false), 7);
    expect(registered, same(callback));
    expect(requestedFrame, isFalse);
  });
}
