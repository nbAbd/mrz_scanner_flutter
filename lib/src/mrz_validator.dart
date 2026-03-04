/// ICAO Doc 9303 Part 3 — check digit algorithm.
///
/// The check digit is computed using a weighted mod-10 sum:
///   - Weights cycle as  7, 3, 1, 7, 3, 1, …
///   - Letters A–Z score (position in alphabet + 10), i.e. A=10, Z=35
///   - Digits  0–9 score their face value
///   - Filler '<' scores 0
class MrzValidator {
  MrzValidator._();

  // Weight cycle per ICAO Doc 9303 §4.9
  static const _weights = [7, 3, 1];

  // ── Public API ─────────────────────────────────────────────────────────────

  /// Compute the check digit for [input] and return it (0–9).
  static int computeCheckDigit(String input) {
    var sum = 0;
    for (var i = 0; i < input.length; i++) {
      sum += _charValue(input[i]) * _weights[i % 3];
    }
    return sum % 10;
  }

  /// Return true if [checkDigitChar] matches the computed check digit for
  /// [input]. The check digit character must be '0'–'9'.
  static bool validate(String input, String checkDigitChar) {
    final expected = int.tryParse(checkDigitChar);
    if (expected == null) return false;
    return computeCheckDigit(input) == expected;
  }

  // ── Private ────────────────────────────────────────────────────────────────

  static int _charValue(String ch) {
    final c = ch.codeUnitAt(0);
    if (c >= 65 && c <= 90) return c - 65 + 10; // A–Z → 10–35
    if (c >= 48 && c <= 57) return c - 48;       // 0–9 → 0–9
    return 0;                                     // '<' → 0
  }
}
