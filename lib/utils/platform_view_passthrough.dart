import 'platform_view_passthrough_stub.dart'
    if (dart.library.html) 'platform_view_passthrough_web.dart' as impl;

/// Allows Flutter taps (play/pause) to reach gesture detectors that sit
/// underneath HTML platform views such as the web `<video>` element.
void enablePlatformViewTapPassthrough() {
  impl.enablePlatformViewTapPassthrough();
}
