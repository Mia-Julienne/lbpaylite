import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lbpay_lite/core/format.dart';

void main() {
  testWidgets('formats balances and local timestamps', (tester) async {
    final now = DateTime(2026, 10, 14, 8);

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            Text(formatBalance(44000)),
            Text(formatSigned(5000)),
            Text(formatSigned(-2500)),
            Text(formatWhen(DateTime(2026, 10, 14, 10, 15), now: now)),
            Text(formatWhen(DateTime(2026, 10, 13, 16, 20), now: now)),
            Text(formatWhen(DateTime(2026, 10, 12, 15, 5), now: now)),
            Text(formatSavedAt(DateTime(2026, 10, 14, 10, 15))),
          ],
        ),
      ),
    );

    expect(find.text('44.000 XAF'), findsOneWidget);
    expect(find.text('+5,000 XAF'), findsOneWidget);
    expect(find.text('-2,500 XAF'), findsOneWidget);
    expect(find.text('Today, 10:15 AM'), findsOneWidget);
    expect(find.text('Yesterday, 4:20 PM'), findsOneWidget);
    expect(find.text('Mon 12 Oct, 3:05 PM'), findsOneWidget);
    expect(find.text('10:15 AM'), findsOneWidget);
  });
}
