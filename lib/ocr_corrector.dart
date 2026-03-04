/// OCR post-processing for MRZ zones.
///
/// ══════════════════════════════════════════════════════════════════════════
/// FORENSIC ANALYSIS — bugs found in v1:
///
/// BUG-1  _lettersToDigits replaces 'D' → '0' globally.
///        In a mixed alphanumeric doc-number like 'ID0271404', the 'D' at
///        position 1 is VALID — it should NOT be touched.
///        Fix: field-level correction must respect context, not be global.
///
/// BUG-2  _normaliseFiller regex only handles '<<<[Kk]+' but ML Kit on
///        Samsung/Huawei devices also returns '<<lK', '<<1<', '<<I<' for
///        filler runs. Added broader pattern.
///
/// BUG-3  _padIfClose inserts padding BEFORE the first '<', which corrupts
///        document numbers. Padding must go at the END (trailing fillers).
///        e.g. 'IDKGZID027140' (29 chars) → 'IDKGZID027140<' not
///             'IDKGZID<027140'
///
/// BUG-4  No checksum-driven correction loop. When a field fails its check
///        digit, we should try all single-char O↔0 / I↔1 / B↔8 swaps
///        and pick the one that makes the checksum pass. This is the key
///        to near-100% accuracy on KGZ IDs.
///
/// BUG-5  correctLine() strips ALL spaces before any other step, which
///        merges adjacent words that aren't part of the MRZ (e.g. OCR picks
///        up card label text). Added a minimum-'<' guard: lines without at
///        least one '<' after correction are dropped.
/// ══════════════════════════════════════════════════════════════════════════
library;

import 'package:mrz_scanner_flutter/src/mrz_validator.dart';

class OcrCorrector {
  OcrCorrector._();

  // ── Confusable pairs: (ocr_char, correct_char) in numeric context ──────────
  // Based on ICAO Doc 9303 Part 3 §4.3 and empirical ML Kit data on OCR-B.
  static const _digitConfusables = {
    'O': '0', 'Q': '0', 'D': '0', 'U': '0', // round shapes
    'I': '1', 'L': '1', // vertical strokes
    'Z': '2', // angled top
    'S': '5', // curves
    'B': '8', // double-loop
    'G': '6', // hook
  };

  static const _letterConfusables = {
    '0': 'O',
    '1': 'I',
    '2': 'Z',
    '5': 'S',
    '8': 'B',
    '6': 'G',
  };

  // ── Public API ─────────────────────────────────────────────────────────────

  /// Normalise a raw OCR line into a clean MRZ candidate.
  ///
  /// Returns empty string if the line cannot possibly be MRZ.
  static String correctLine(String raw) {
    var text = raw.trim();
    if (text.isEmpty) return '';

    // Step 1 – Cyrillic homoglyph transliteration.
    // KGZ cards have Cyrillic text near the MRZ zone. ML Kit frequently
    // outputs Cyrillic А/О/К/С/Е/etc instead of their visually identical
    // Latin counterparts. Must run BEFORE sanitisation (step 5) to prevent
    // these characters from being replaced with '<'.
    text = _transliterateCyrillicHomoglyphs(text);

    // Step 2 – filler look-alikes (before space strip, order matters)
    text = _normaliseFiller(text);

    // Step 3 – strip ALL whitespace (ML Kit inserts spaces between OCR-B glyphs)
    text = text.replaceAll(' ', '').replaceAll('\t', '');

    // Step 4 – uppercase
    text = text.toUpperCase();

    // Step 5 – sanitise: replace non-MRZ chars with '<'
    text = _sanitiseChars(text);

    // Step 6 – pad trailing end if close to a valid length (BUG-3 fix)
    text = _padTrailing(text);

    // Step 7 – must contain at least one '<' to be MRZ (BUG-5 fix)
    if (!text.contains('<')) return '';

    return text;
  }

  /// Position-aware field correction.
  ///
  /// [expectDigits] = true  → letters that look like digits are replaced
  /// [expectDigits] = false → digits that look like letters are replaced
  ///
  /// This is a GLOBAL replacement — use only on fields that are purely
  /// numeric or purely alphabetic. For mixed fields (doc numbers), use
  /// [correctFieldWithChecksum] instead.
  static String fixField(String input, {required bool expectDigits}) {
    if (expectDigits) return _lettersToDigits(input);
    return _digitsToLetters(input);
  }

  /// Checksum-driven field correction.
  ///
  /// Algorithm:
  ///   1. If current value already passes checksum → return as-is.
  ///   2. Generate all single-char substitutions using confusable pairs.
  ///   3. Return the first substitution that makes checksum pass.
  ///   4. If no single substitution works, try double substitutions.
  ///   5. If still failing, return best-effort (original with basic fix).
  ///
  /// For mixed-alpha fields (e.g. KGZ doc numbers 'ID1234567'), both
  /// digit→letter AND letter→digit substitutions are tried so that
  /// OCR errors like I→1 and O→0 are correctable in either direction.
  static String correctFieldWithChecksum(
    String field,
    String checkChar, {
    required bool isNumeric,
  }) {
    if (MrzValidator.validate(field, checkChar)) return field;

    final subs = _buildSubstitutionMap(isNumeric);

    // ── Single substitution pass ───────────────────────────────────────────
    for (var i = 0; i < field.length; i++) {
      final replacements = subs[field[i]];
      if (replacements == null) continue;

      for (final r in replacements) {
        final candidate = field.substring(0, i) + r + field.substring(i + 1);
        if (MrzValidator.validate(candidate, checkChar)) return candidate;
      }
    }

    // ── Double substitution pass ───────────────────────────────────────────
    for (var i = 0; i < field.length; i++) {
      final r1List = subs[field[i]];
      if (r1List == null) continue;

      for (final r1 in r1List) {
        final attempt1 = field.substring(0, i) + r1 + field.substring(i + 1);

        for (var j = i + 1; j < attempt1.length; j++) {
          final r2List = subs[attempt1[j]];
          if (r2List == null) continue;

          for (final r2 in r2List) {
            final candidate =
                attempt1.substring(0, j) + r2 + attempt1.substring(j + 1);
            if (MrzValidator.validate(candidate, checkChar)) return candidate;
          }
        }
      }
    }

    return isNumeric ? _lettersToDigits(field) : field;
  }

  /// Build the substitution map based on field type.
  /// Pure-numeric fields only try letter→digit; mixed fields try both.
  static Map<String, List<String>> _buildSubstitutionMap(bool isNumeric) {
    if (isNumeric) {
      return _digitConfusables.map((k, v) => MapEntry(k, [v]));
    }
    final merged = <String, List<String>>{};
    _digitConfusables.forEach((k, v) {
      merged.putIfAbsent(k, () => []).add(v);
    });
    _letterConfusables.forEach((k, v) {
      merged.putIfAbsent(k, () => []).add(v);
    });
    return merged;
  }

  // ── Private helpers ────────────────────────────────────────────────────────

  /// Cyrillic → Latin homoglyph table.
  ///
  /// ML Kit reads Latin MRZ characters as their visually identical Cyrillic
  /// counterparts when Cyrillic text is nearby (common on KGZ, RUS, UZB cards).
  /// Without transliteration, _sanitiseChars replaces them with '<', corrupting
  /// surnames like ASANOVA → <S<NOV< and country codes like KGZ → <GZ.
  static const _cyrillicToLatin = {
    '\u0410': 'A', '\u0430': 'A', // А а
    '\u0412': 'B', '\u0432': 'B', // В в (looks like B)
    '\u0415': 'E', '\u0435': 'E', // Е е
    '\u041A': 'K', '\u043A': 'K', // К к
    '\u041C': 'M', '\u043C': 'M', // М м
    '\u041D': 'H', '\u043D': 'H', // Н н (looks like H)
    '\u041E': 'O', '\u043E': 'O', // О о
    '\u0420': 'P', '\u0440': 'P', // Р р (looks like P)
    '\u0421': 'C', '\u0441': 'C', // С с (looks like C)
    '\u0422': 'T', '\u0442': 'T', // Т т
    '\u0423': 'Y', '\u0443': 'Y', // У у (looks like Y)
    '\u0425': 'X', '\u0445': 'X', // Х х
  };

  static String _transliterateCyrillicHomoglyphs(String text) {
    var t = text;
    _cyrillicToLatin.forEach((cyrillic, latin) {
      t = t.replaceAll(cyrillic, latin);
    });
    return t;
  }

  /// Replace Unicode characters that look like the MRZ filler '<'.
  /// Covers all known ML Kit artefacts across Android OEMs.
  static String _normaliseFiller(String text) {
    var t = text
        .replaceAll('\u2039', '<') // ‹
        .replaceAll('\u203A', '<') // ›
        .replaceAll('\u00AB', '<') // «
        .replaceAll('\u00BB', '<') // »
        .replaceAll('\u226A', '<') // ≪
        .replaceAll('\u226B', '<') // ≫
        .replaceAll('\u27E8', '<') // ⟨
        .replaceAll('\u27E9', '<') // ⟩
        .replaceAll('\u300A', '<') // 《
        .replaceAll('\u300B', '<') // 》
        .replaceAll('<*', '<<');

    // K/k immediately followed by 2+ consecutive '<' is a misread filler.
    // On 2005 KGZ cards the OCR-B '<' glyph degrades and ML Kit reads it
    // as 'K' at name/filler boundaries (e.g. ASANOVAK<< instead of ASANOVA<<<).
    // Safe for compound names like OMURBEK<KYZY because K is followed by
    // only a single '<' there, not two or more.
    t = t.replaceAll(RegExp(r'[Kk](?=<{2,})'), '<');

    // Stray chars in the MIDDLE of filler runs: <<<K<<<, <<<1<<<, etc.
    // Lookahead (?=<) prevents eating valid check digits at line end.
    t = t.replaceAllMapped(
      RegExp(r'(<{2,})[KkIiLl1](?=<)'),
      (m) => '${m.group(1)!}<',
    );

    return t;
  }

  /// Replace any character that is not A–Z, 0–9, or '<' with '<'.
  static String _sanitiseChars(String text) {
    final buf = StringBuffer();
    for (final ch in text.split('')) {
      if (_isMrzChar(ch)) {
        buf.write(ch);
      } else {
        buf.write('<');
      }
    }
    return buf.toString();
  }

  static bool _isMrzChar(String ch) {
    final c = ch.codeUnitAt(0);
    return (c >= 65 && c <= 90) || // A–Z
        (c >= 48 && c <= 57) || // 0–9
        c == 60; // '<'
  }

  /// Pad trailing end of line to nearest valid MRZ length (BUG-3 fix).
  ///
  /// v1 inserted padding before first '<', which corrupted document numbers
  /// like 'ID0271404<' → 'ID<0271404'. Correct behaviour: append '<' to end.
  static String _padTrailing(String text) {
    const targets = [30, 36, 44];
    for (final target in targets) {
      final delta = target - text.length;
      // Allow padding up to 5 missing chars (OCR sometimes clips end of line)
      if (delta > 0 && delta <= 5) {
        return text + '<' * delta;
      }
    }
    return text;
  }

  // ── Substitution tables ────────────────────────────────────────────────────

  /// Global letter→digit replacement for purely numeric fields.
  /// NOTE: Do NOT use on mixed alphanumeric fields (document numbers).
  static String _lettersToDigits(String input) {
    var s = input;
    _digitConfusables.forEach((letter, digit) {
      s = s.replaceAll(letter, digit);
    });
    return s;
  }

  /// Global digit→letter replacement for purely alphabetic fields.
  static String _digitsToLetters(String input) {
    var s = input;
    _letterConfusables.forEach((digit, letter) {
      s = s.replaceAll(digit, letter);
    });
    return s;
  }
}
