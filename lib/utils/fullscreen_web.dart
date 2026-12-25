import 'dart:async';
import 'dart:html' as html;

Future<void> toggleFullscreenPlatform(bool enable) async {
  try {
    if (enable) {
      if (html.document.fullscreenElement == null) {
        await html.document.documentElement?.requestFullscreen();
      }
    } else {
      if (html.document.fullscreenElement != null) {
        html.document.exitFullscreen();
      }
    }
  } catch (_) {
    // Ignore error if browser blocks auto-fullscreen or unsupported
  }
}

bool isFullscreenPlatform() {
  return html.document.fullscreenElement != null;
}

StreamSubscription<void>? listenFullscreenChangePlatform(
    void Function(bool isFullscreen) callback) {
  return html.document.onFullscreenChange.listen((_) {
    final isFull = html.document.fullscreenElement != null;
    callback(isFull);
  });
}
