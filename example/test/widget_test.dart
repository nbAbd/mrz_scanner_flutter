import 'package:flutter_test/flutter_test.dart';
import 'package:mrz_scanner_flutter_example/main.dart';

void main() {
  testWidgets('Home screen renders scan buttons', (WidgetTester tester) async {
    await tester.pumpWidget(const ExampleApp());

    expect(find.text('MRZ Scanner'), findsOneWidget);
    expect(find.text('Scan Passport (TD3)'), findsOneWidget);
    expect(find.text('Scan ID Card (TD1)'), findsOneWidget);
    expect(find.text('Scan TD2 Document'), findsOneWidget);
  });
}
