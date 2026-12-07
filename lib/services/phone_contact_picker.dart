import 'package:flutter/services.dart';

/// Normalizes pasted or picked Indian phone numbers to 10 digits by stripping
/// country codes (+91 / 91 / 0091) and trunk prefixes (0).
class PhoneNumberNormalizer {
  PhoneNumberNormalizer._();

  static String extractTenDigitIndianNumber(String raw) {
    var digits = raw.replaceAll(RegExp(r'\D'), '');

    if (digits.length > 10 && digits.startsWith('0091')) {
      digits = digits.substring(4);
    }
    if (digits.length > 10 && digits.startsWith('91')) {
      digits = digits.substring(2);
    }
    while (digits.length > 10 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }

    if (digits.length > 10) {
      digits = digits.substring(digits.length - 10);
    }

    return digits;
  }
}

/// Formatter that strips non-digits and any leading country code on paste,
/// keeping at most 10 digits.
class IndianPhoneInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final rawDigits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final normalized =
        PhoneNumberNormalizer.extractTenDigitIndianNumber(newValue.text);

    // If the user simply typed past 10 digits manually (only +1 char), ignore
    // the extra keystroke instead of shifting digits from the left.
    final oldDigits = oldValue.text.replaceAll(RegExp(r'\D'), '');
    if (oldDigits.length == 10 && rawDigits.length == 11) {
      return oldValue;
    }

    final offset = normalized.length;
    return TextEditingValue(
      text: normalized,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}

/// Result returned from the native Android Contacts picker.
class PickedPhoneContact {
  const PickedPhoneContact({
    required this.name,
    required this.phoneDigits,
  });

  final String name;
  final String phoneDigits;
}

/// Invokes the system Android Contacts app via MethodChannel without requiring
/// broad READ_CONTACTS runtime permission.
class PhoneContactPicker {
  static const MethodChannel _channel = MethodChannel('com.safeher.ai/contacts');

  Future<PickedPhoneContact?> pickContact() async {
    final result = await _channel.invokeMapMethod<String, dynamic>('pickContact');
    if (result == null) return null;

    final name = (result['name'] as String? ?? '').trim();
    final rawPhone = result['phone'] as String? ?? '';
    final digits = PhoneNumberNormalizer.extractTenDigitIndianNumber(rawPhone);

    return PickedPhoneContact(
      name: name,
      phoneDigits: digits,
    );
  }
}
