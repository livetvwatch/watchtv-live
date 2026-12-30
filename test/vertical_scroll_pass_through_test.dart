import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:watchtv_live/widgets/vertical_scroll_pass_through.dart';

void main() {
  testWidgets(
      'VerticalScrollPassThrough forwards diagonal vertical scroll to outer list',
      (tester) async {
    final outerCtrl = ScrollController();
    final innerCtrl = ScrollController();
    addTearDown(outerCtrl.dispose);
    addTearDown(innerCtrl.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 400,
            child: ListView(
              controller: outerCtrl,
              children: [
                SizedBox(
                  height: 150,
                  child: ListView.builder(
                    controller: innerCtrl,
                    scrollDirection: Axis.horizontal,
                    itemCount: 10,
                    itemBuilder: (_, __) => const VerticalScrollPassThrough(
                      child: SizedBox(
                        width: 120,
                        height: 150,
                        child: ColoredBox(color: Colors.red),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 1000),
              ],
            ),
          ),
        ),
      ),
    );

    final center = tester.getCenter(find.byType(VerticalScrollPassThrough).first);

    // Send diagonal vertical scroll directly over the horizontal item.
    final atCenter = TestPointer(1, PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(atCenter.hover(center));
    await tester.sendEventToBinding(atCenter.scroll(const Offset(4, 120)));
    await tester.pumpAndSettle();

    expect(outerCtrl.offset, greaterThan(0));
    expect(innerCtrl.offset, 0);

    // Horizontal-dominant scroll still scrolls the horizontal rail.
    outerCtrl.jumpTo(0);
    await tester.pumpAndSettle();
    final updatedCenter =
        tester.getCenter(find.byType(VerticalScrollPassThrough).first);
    await tester.sendEventToBinding(atCenter.hover(updatedCenter));
    await tester.sendEventToBinding(atCenter.scroll(const Offset(120, 4)));
    await tester.pumpAndSettle();

    expect(innerCtrl.offset, greaterThan(0));
  });
}
