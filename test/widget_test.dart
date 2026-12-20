import 'package:flutter_test/flutter_test.dart';
import 'package:pocketpad/main.dart';

void main() {
  testWidgets('PocketPad renders Mouse, Keyboard, and Controller tabs', (tester) async {
    await tester.pumpWidget(const PocketPadApp());
    expect(find.text('PocketPad'), findsOneWidget);
    expect(find.text('Mouse'), findsOneWidget);
    expect(find.text('Keyboard'), findsOneWidget);
    expect(find.text('Controller'), findsOneWidget);
  });
}
