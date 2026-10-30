// The one rule for a resident's contact number.
//
// The field is optional, but when it is filled in the barangay office has to
// be able to text it — so both places it is typed (registration and the
// profile dialog) run the same rule and send the same canonical
// `09XXXXXXXXX` form. Keeping it in one file is what stops the two screens
// from drifting: before this, the text was stored exactly as typed, so `abc`
// and `0917` both reached the API and nobody could be contacted.
class ContactNumber {
  const ContactNumber._();

  /// What an acceptable number looks like, used as the field hint.
  static const example = '0917 555 1234';

  /// The sentence shown under the field (or in the profile banner) when the
  /// typed value cannot be turned into a number the office could text.
  static const error = 'Use 11 digits, e.g. 0917 555 1234';

  /// Spaces and dashes are how people actually write numbers down; they are
  /// not part of the value.
  static final _separators = RegExp(r'[\s\-]');
  static final _canonical = RegExp(r'^09\d{9}$');

  /// Returns the canonical `09XXXXXXXXX` form.
  ///
  /// `''` comes back when [raw] is blank, because the field is optional. `null`
  /// means "not a mobile number" — the caller shows [error] and sends nothing.
  /// Accepted: `09XXXXXXXXX`, `+639XXXXXXXXX`, `639XXXXXXXXX`, and the same
  /// three with spaces or dashes between the groups.
  static String? normalize(String? raw) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return '';
    var digits = trimmed.replaceAll(_separators, '');
    if (digits.startsWith('+')) digits = digits.substring(1);
    if (digits.startsWith('63')) digits = '0${digits.substring(2)}';
    if (!_canonical.hasMatch(digits)) return null;
    return digits;
  }

  /// `true` when [raw] is blank or a valid number.
  static bool isValid(String? raw) => normalize(raw) != null;
}