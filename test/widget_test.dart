import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mrz_scanner_flutter/mrz_scanner_flutter.dart';

void main() {
  group('MrzResultDisplayWidget', () {
    late MrzResult sampleResult;

    setUp(() {
      sampleResult = MrzResult(
        format: MrzFormat.td1,
        documentType: 'I',
        countryCode: 'KGZ',
        surnames: 'TEST',
        givenNames: 'USER',
        documentNumber: 'ID1234567',
        nationalityCode: 'KGZ',
        birthDate: DateTime(1990, 1, 15),
        sex: MrzSex.male,
        expiryDate: DateTime(2030, 12, 31),
        optionalData1: '',
        optionalData2: null,
        raw: const ['IDKGZID1234567<<<<<<<<<<<<<<', '9001151M3012318KGZ<<<<<<<<<<<0', 'TEST<<USER<<<<<<<<<<<<<<<<<<<<<<'],
        checksumValid: true,
      );
    });

    testWidgets('shows result fields and Retry button when onScanAgain provided', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MrzResultDisplayWidget(
              result: sampleResult,
              onScanAgain: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('TEST'), findsOneWidget);
      expect(find.text('USER'), findsOneWidget);
      expect(find.text('ID1234567'), findsOneWidget);
    });

    testWidgets('shows Retry and Confirm when both callbacks provided', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MrzResultDisplayWidget(
              result: sampleResult,
              onScanAgain: () {},
              onConfirm: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Confirm'), findsOneWidget);
    });

    testWidgets('hides action buttons when no callbacks', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MrzResultDisplayWidget(result: sampleResult),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Retry'), findsNothing);
      expect(find.text('Confirm'), findsNothing);
    });
  });
}
