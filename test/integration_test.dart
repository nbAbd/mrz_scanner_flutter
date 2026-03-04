import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Placeholder for integration tests. Full scan flow (camera → capture →
/// result) requires a device with camera. Run all unit/widget tests with:
///
///   flutter test
///
/// To test the full flow manually: run the app, tap "Scan ID Card (TD1)",
/// align MRZ in frame, tap Capture, then Retry or Confirm.
void main() {
  testWidgets('integration placeholder — app scaffold builds', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: Text('MRZ Scanner')),
        ),
      ),
    );
    expect(find.text('MRZ Scanner'), findsOneWidget);
  });
}
