import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:watchtv_live/utils/screen_wake_lock.dart';

void main() {
  setUp(ScreenWakeLock.resetForTest);
  tearDown(ScreenWakeLock.resetForTest);

  test('stays awake until every owner releases its request', () async {
    final toggles = <bool>[];
    ScreenWakeLock.debugToggleOverride = (enable) async {
      toggles.add(enable);
    };

    final home = Object();
    final player = Object();

    await ScreenWakeLock.acquire(home);
    expect(toggles, [true]);

    await ScreenWakeLock.acquire(player);
    expect(toggles, [true]);

    // Closing the player must not let the screen sleep while Home still plays.
    await ScreenWakeLock.release(player);
    expect(toggles, [true]);
    expect(ScreenWakeLock.isHeld, isTrue);

    await ScreenWakeLock.release(home);
    expect(toggles, [true, false]);
    expect(ScreenWakeLock.isHeld, isFalse);

    // Repeated releases are no-ops.
    await ScreenWakeLock.release(home);
    expect(toggles, [true, false]);
  });

  test('serializes overlapping toggles and settles on the latest state',
      () async {
    final gate = Completer<void>();
    final toggles = <bool>[];
    ScreenWakeLock.debugToggleOverride = (enable) async {
      toggles.add(enable);
      if (toggles.length == 1) await gate.future;
    };

    final owner = Object();
    final acquireFuture = ScreenWakeLock.acquire(owner);
    await Future<void>.delayed(Duration.zero);

    final releaseFuture = ScreenWakeLock.update(owner, false);
    gate.complete();
    await Future.wait([acquireFuture, releaseFuture]);

    expect(toggles, [true, false]);
    expect(ScreenWakeLock.isHeld, isFalse);
  });

  test('update mirrors the requested state', () async {
    final toggles = <bool>[];
    ScreenWakeLock.debugToggleOverride = (enable) async {
      toggles.add(enable);
    };
    final owner = Object();

    await ScreenWakeLock.update(owner, true);
    await ScreenWakeLock.update(owner, true);
    await ScreenWakeLock.update(owner, false);
    await ScreenWakeLock.update(owner, false);

    expect(toggles, [true, false]);
  });
}
