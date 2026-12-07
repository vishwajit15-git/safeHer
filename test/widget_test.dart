import 'package:flutter_test/flutter_test.dart';
import 'package:safe_her_ai/main.dart';
import 'package:safe_her_ai/services/phone_contact_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('SafeHerApp renders initial home screen',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'location_tracking_enabled': false});
    await tester.pumpWidget(const SafeHerApp());

    expect(find.text('SafeHer AI'), findsOneWidget);
    expect(find.text('SOS — HOLD 2 SEC'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Contacts'), findsOneWidget);
  });

  test('PhoneNumberNormalizer strips country codes and formatting', () {
    expect(
      PhoneNumberNormalizer.extractTenDigitIndianNumber('+91 98765 43210'),
      '9876543210',
    );
    expect(
      PhoneNumberNormalizer.extractTenDigitIndianNumber('919876543210'),
      '9876543210',
    );
    expect(
      PhoneNumberNormalizer.extractTenDigitIndianNumber('0091-98765-43210'),
      '9876543210',
    );
    expect(
      PhoneNumberNormalizer.extractTenDigitIndianNumber('09876543210'),
      '9876543210',
    );
    expect(
      PhoneNumberNormalizer.extractTenDigitIndianNumber('9123456789'),
      '9123456789',
    );
  });
}
