import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// App-wide, reference-counted keep-screen-on manager.
///
/// Several screens can require the display to stay awake at the same time
/// (for example the Home inline player can still be playing while the full
/// player screen is opened and then closed). Calling [WakelockPlus.disable]
/// directly from one screen's dispose therefore turns the screen off timeout
/// back on even though another player is still active.
class ScreenWakeLock {
  ScreenWakeLock._();

  static final Set<Object> _owners = <Object>{};
  static bool _desired = false;
  static bool _syncing = false;
  static bool _syncQueued = false;

  /// Optional hook used by tests to capture toggles without platform channels.
  @visibleForTesting
  static Future<void> Function(bool enable)? debugToggleOverride;

  static bool get isHeld => _owners.isNotEmpty;

  /// Keeps the screen awake while [owner] needs it.
  static Future<void> acquire(Object owner) async {
    final wasHeld = _owners.isNotEmpty;
    final added = _owners.add(owner);
    if (added && !wasHeld) {
      await _sync();
    }
  }

  /// Releases [owner]'s request. Once no owners remain the screen may sleep.
  static Future<void> release(Object owner) async {
    final removed = _owners.remove(owner);
    if (removed && _owners.isEmpty) {
      await _sync();
    }
  }

  /// Declaratively sets whether [owner] needs the screen awake.
  static Future<void> update(Object owner, bool keepAwake) =>
      keepAwake ? acquire(owner) : release(owner);

  /// Re-applies the current keep-awake state to the platform window.
  ///
  /// Useful after returning from background/activity recreation where the
  /// native window flag may have been reset.
  static Future<void> reapply() => _sync();

  static Future<void> _sync() async {
    _desired = _owners.isNotEmpty;
    if (_syncing) {
      _syncQueued = true;
      return;
    }
    _syncing = true;
    try {
      while (true) {
        _syncQueued = false;
        final target = _desired;
        try {
          final override = debugToggleOverride;
          if (override != null) {
            await override(target);
          } else {
            await WakelockPlus.toggle(enable: target);
          }
        } catch (e) {
          debugPrint('ScreenWakeLock toggle($target) failed: $e');
        }
        if (!_syncQueued && _desired == target) break;
      }
    } finally {
      _syncing = false;
    }
  }

  @visibleForTesting
  static void resetForTest() {
    _owners.clear();
    _desired = false;
    _syncing = false;
    _syncQueued = false;
    debugToggleOverride = null;
  }
}
