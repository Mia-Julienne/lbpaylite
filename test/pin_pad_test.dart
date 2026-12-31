import 'package:flutter_test/flutter_test.dart';
import 'package:lbpay_lite/widgets/pin_pad.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets('PinPad keys share a 3 by 4 grid at $width dp', (tester) async {
      final controller = PinPadController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: PinPad(controller: controller, onSubmit: (_) {}),
              ),
            ),
          ),
        ),
      );

      final boxes = <Rect>[];
      for (final key in [
        for (var digit = 1; digit <= 9; digit++) 'pin-key-$digit',
        'pin-key-delete',
        'pin-key-0',
        'pin-key-submit',
      ]) {
        final rect = tester.getRect(find.byKey(ValueKey<String>(key)));
        boxes.add(rect);
      }

      final first = boxes.first;
      for (final rect in boxes) {
        expect(rect.width, closeTo(first.width, 0.001));
        expect(rect.height, 56);
      }
      for (var index = 0; index < boxes.length; index++) {
        final row = index ~/ 3;
        final column = index % 3;
        expect(boxes[index].center.dx, closeTo(boxes[column].center.dx, 0.001));
        expect(
          boxes[index].center.dy,
          closeTo(boxes[row * 3].center.dy, 0.001),
        );
      }

      controller.dispose();
    });
  }
}
