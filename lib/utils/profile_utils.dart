import '../config/account_policy.dart';
import 'countries.dart';

final RegExp _emailPattern = RegExp(
  r"^[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}$",
);

// Letters from any language (so names in Nepali/Devanagari work), plus
// spaces, apostrophes, hyphens and dots.
final RegExp _namePattern = RegExp(
  r"^[\p{L}\p{M}][\p{L}\p{M}'’.\- ]*$",
  unicode: true,
);

const int _maxNameLength = 40;

/// Trims and collapses runs of spaces: "  Ram   Kundan " -> "Ram Kundan".
String cleanName(String value) => value.trim().replaceAll(RegExp(r'\s+'), ' ');

/// "First Middle Last", leaving out the middle name when there is none.
String composeFullName(String first, String middle, String last) {
  return [cleanName(first), cleanName(middle), cleanName(last)]
      .where((part) => part.isNotEmpty)
      .join(' ');
}

/// Best-guess split of a single full name into [first, middle, last], used
/// only to pre-fill a form the user then confirms or corrects.
List<String> splitFullName(String full) {
  final parts = cleanName(full).split(' ').where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return ['', '', ''];
  if (parts.length == 1) return [parts.first, '', ''];
  return [parts.first, parts.sublist(1, parts.length - 1).join(' '), parts.last];
}

String? validateEmail(String? value) {
  final email = (value ?? '').trim();
  if (email.isEmpty) return 'Enter your email address';
  if (email.length > 254 || email.contains('..') || !_emailPattern.hasMatch(email)) {
    return 'Enter a valid email address';
  }
  return null;
}

String? validateRequiredName(String? value, String label) {
  final name = cleanName(value ?? '');
  if (name.isEmpty) return '$label is required';
  if (name.length > _maxNameLength) return '$label is too long';
  if (!_namePattern.hasMatch(name)) return 'Use letters only in $label';
  return null;
}

String? validateOptionalName(String? value, String label) {
  final name = cleanName(value ?? '');
  if (name.isEmpty) return null;
  return validateRequiredName(name, label);
}

/// Whole years between [dob] and [today] (default: now).
int ageInYears(DateTime dob, [DateTime? today]) {
  final now = today ?? DateTime.now();
  var age = now.year - dob.year;
  if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) {
    age--;
  }
  return age;
}

bool meetsMinimumAge(DateTime dob, [DateTime? today]) =>
    ageInYears(dob, today) >= AccountPolicy.minimumAgeYears;

// ---------------------------------------------------------------------------
// Phone numbers
// ---------------------------------------------------------------------------

String _digitsOnly(String value) => value.replaceAll(RegExp(r'[\s\-()]'), '');

/// Validates the part of the number AFTER the country code.
String? validatePhoneNumber(Country country, String? value) {
  final digits = _digitsOnly(value ?? '');
  if (digits.isEmpty) return 'Phone number is required';
  if (!RegExp(r'^\d+$').hasMatch(digits)) return 'Use digits only';

  if (country.iso == 'NP') {
    // Nepal mobile numbers: 10 digits, starting with 9 (e.g. 98XXXXXXXX).
    if (!RegExp(r'^9\d{9}$').hasMatch(digits)) {
      return 'Enter a 10-digit Nepal mobile number starting with 9';
    }
    return null;
  }

  if (digits.length < 6 || digits.length > 14) {
    return 'Enter a valid phone number';
  }
  return null;
}

/// "+977" + "9812345678" -> "+9779812345678". A leading 0 (the "trunk
/// prefix" many countries write before the number) is dropped.
String composePhone(Country country, String national) {
  var digits = _digitsOnly(national);
  if (country.iso != 'NP' && digits.startsWith('0')) {
    digits = digits.substring(1);
  }
  return '${country.dialCode}$digits';
}

class PhoneParts {
  final Country country;
  final String national;

  const PhoneParts(this.country, this.national);
}

/// Splits a stored "+9779812345678" back into country + number, so it can be
/// shown in the form. Unknown or empty -> Nepal with an empty number.
PhoneParts parsePhone(String? stored) {
  final value = (stored ?? '').trim();
  if (!value.startsWith('+')) return const PhoneParts(nepal, '');

  // Longest dial code first, so "+971" wins over "+97".
  final byLength = [...countries]
    ..sort((a, b) => b.dialCode.length.compareTo(a.dialCode.length));
  for (final country in byLength) {
    if (value.startsWith(country.dialCode)) {
      return PhoneParts(country, value.substring(country.dialCode.length));
    }
  }
  return const PhoneParts(nepal, '');
}
