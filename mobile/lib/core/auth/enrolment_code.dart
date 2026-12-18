/// Enrolment codes are 10 Crockford base-32 characters, shown on the web as
/// `7K3QD-M9X2P`. People type them with spaces, dashes, lower case, and O for 0
/// or I/L for 1; the server accepts all of that, and so does this.
library;

const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/// Upper-cased, separators removed, look-alikes mapped. Null when it cannot
/// be a code.
String? normaliseEnrolmentCode(String input) {
  final cleaned = input
      .toUpperCase()
      .replaceAll(RegExp(r'[\s\-_.]'), '')
      .replaceAll('O', '0')
      .replaceAll(RegExp('[IL]'), '1');
  if (cleaned.length != 10) return null;
  for (final rune in cleaned.split('')) {
    if (!_alphabet.contains(rune)) return null;
  }
  return cleaned;
}

/// `7K3QDM9X2P` -> `7K3QD-M9X2P`, for showing back to the person.
String formatEnrolmentCode(String normalised) => normalised.length == 10
    ? '${normalised.substring(0, 5)}-${normalised.substring(5)}'
    : normalised;
