import 'dart:async';
import 'fullscreen_stub.dart'
    if (dart.library.html) 'fullscreen_web.dart';

abstract class AppFullscreen {
  static Future<void> toggle(bool enable) async {
    await toggleFullscreenPlatform(enable);
  }

  static bool isFullscreen() {
    return isFullscreenPlatform();
  }

  static StreamSubscription<void>? listenFullscreenChange(
      void Function(bool isFullscreen) callback) {
    return listenFullscreenChangePlatform(callback);
  }
}
