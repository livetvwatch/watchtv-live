import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Lets vertical mouse-wheel and trackpad scroll events pass cleanly through
/// horizontal rails and carousels to the nearest vertical [Scrollable], while
/// preserving horizontal swipe/scroll gestures.
class VerticalScrollPassThrough extends StatelessWidget {
  final Widget child;

  const VerticalScrollPassThrough({
    super.key,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent) return;

        // Allow Shift + mouse wheel to keep scrolling the horizontal rail.
        final shiftFlip = event.kind == PointerDeviceKind.mouse &&
            HardwareKeyboard.instance.isShiftPressed;
        if (shiftFlip) return;

        final dx = event.scrollDelta.dx;
        final dy = event.scrollDelta.dy;
        // Only intercept vertical-dominant scrolls (including trackpad wobble).
        if (dy == 0.0 || dy.abs() < dx.abs()) return;

        final vertical = Scrollable.maybeOf(context, axis: Axis.vertical);
        if (vertical == null) return;
        final position = vertical.position;
        if (!position.hasPixels) return;

        final target = (position.pixels + dy).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
        if (target == position.pixels) return;

        GestureBinding.instance.pointerSignalResolver.register(event, (e) {
          final scrollEvent = e as PointerScrollEvent;
          final liveTarget = (position.pixels + scrollEvent.scrollDelta.dy)
              .clamp(position.minScrollExtent, position.maxScrollExtent);
          if (liveTarget != position.pixels) {
            position.pointerScroll(scrollEvent.scrollDelta.dy);
            scrollEvent.respond(allowPlatformDefault: false);
          }
        });
      },
      child: child,
    );
  }
}
