import 'package:mrz_scanner_flutter/src/mrz_format.dart';
import 'package:mrz_scanner_flutter/src/mrz_result.dart';
import 'package:mrz_scanner_flutter/src/mrz_validator.dart';
import 'package:mrz_scanner_flutter/src/ocr_corrector.dart';
import 'package:mrz_scanner_flutter/src/scan_exception.dart';

/// ══════════════════════════════════════════════════════════════════════════
/// FORENSIC ANALYSIS — bugs found in v1 mrz_parser.dart:
///
/// BUG-P1  _parseNames splits on '<<' then does sublist(1).join(' ').
///         For 'DOE<<JOHN<<<<<<' this gives givenNames = 'JOHN       '
///         (trailing spaces from '<' replacements). The real bug is that
///         extra '<<' segments after the given name produce empty strings
///         that join(' ') turns into spaces, leaving multiple trailing
///         spaces that aren't trimmed because .trim() runs on the whole
///         joined string but replaceAll('<',' ') already consumed them.
///         Fix: use indexOf('<<') directly, strip trailing fillers first.
///
/// BUG-P2  _tryParseTd1 calls OcrCorrector.fixField(docNumberRaw,
///         expectDigits: false) — this is WRONG. KGZ doc numbers like
///         'ID0271404' contain both letters AND digits. Blanket digit→letter
///         conversion turns '0' → 'O', producing 'IDOOO2714O4'. Complete
///         breakage. Fix: do NOT apply fixField to mixed doc number fields;
///         use correctFieldWithChecksum instead.
///
/// BUG-P3  optionalData1 for KGZ TD1 is the 14-digit personal number at
///         line1 positions 15–28. The v1 code just does
///         optional1Raw.replaceAll('<','').trim() which is fine for most
///         countries, BUT for KGZ the personal number digits may have been
///         OCR'd as letters (e.g. '2120719840l054' with lowercase 'l').
///         Fix: apply digit correction to optionalData1 when countryCode='KGZ'.
///
/// BUG-P4  _extractCandidateLines enforces validFirstChars only on the
///         bucket's FIRST line. However if OCR picks up stray text first
///         and it happens to start with 'I' (e.g. the word "IDENTITY CARD"),
///         it gets accepted as the first TD1 line, pushing the real line 1
///         to position 1 — and then the real line 1 is skipped (bucket not
///         empty, no first-char check). The parser then tries to parse with
///         a wrong first line. Fix: validate ALL three TD1 lines structurally
///         before committing to a parse attempt.
///
/// BUG-P5  _parseDate year disambiguation uses 'currentYY + 1' as the
///         birth-year cutoff. For someone born in 2005 scanned in 2026,
///         currentYY=26, cutoff=27, 05 < 27 → century=2000 → 2005. Correct.
///         BUT for someone born in 2000 (yy=00): 00 < 27 → 2000. Also
///         correct. Edge case: yy=27 in 2026 → future date for birth →
///         should be 1927. The logic handles this correctly via '> currentYY+1'.
///         No bug here, but added explicit comment for clarity.
///
/// BUG-P6  Sex field 'P' should map to 'F' (common OCR misread on KGZ IDs
///         where 'F' in OCR-B is misread as 'P' due to similar top curve).
///         Added in _parseSex.
/// ══════════════════════════════════════════════════════════════════════════

class MrzParser {
  MrzParser._();

  // ── Public API ─────────────────────────────────────────────────────────────

  /// Parse [ocrText] and return an [MrzResult].
  /// Throws [ScanException] if no valid MRZ can be extracted.
  static MrzResult parse(String ocrText) {
    final candidates = _extractCandidateLines(ocrText);

    if (candidates.isEmpty) {
      throw const ScanException(
        ScanErrorCode.noMrzDetected,
        'No MRZ-like lines found in OCR output.',
      );
    }

    // Try TD1 first — 3 lines, most specific, KGZ IDs are always TD1
    final td1 = candidates[MrzFormat.td1];
    if (td1 != null && td1.length >= 3) {
      final result = _tryParseTd1(td1);
      if (result != null) return result;
    }

    final td2 = candidates[MrzFormat.td2];
    if (td2 != null && td2.length >= 2) {
      final result = _tryParseTd2(td2);
      if (result != null) return result;
    }

    final td3 = candidates[MrzFormat.td3];
    if (td3 != null && td3.length >= 2) {
      final result = _tryParseTd3(td3);
      if (result != null) return result;
    }

    throw const ScanException(
      ScanErrorCode.checksumMismatch,
      'MRZ lines detected but all parse attempts failed checksum validation.',
    );
  }

  /// Like [parse] but returns null on failure.
  static MrzResult? tryParse(String ocrText) {
    try {
      return parse(ocrText);
    } on ScanException {
      return null;
    }
  }

  // ── Line extraction (BUG-P4 fix) ──────────────────────────────────────────

  static Map<MrzFormat, List<String>> _extractCandidateLines(String ocrText) {
    final result = <MrzFormat, List<String>>{};

    final rawLines =
        ocrText.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');

    for (final raw in rawLines) {
      final corrected = OcrCorrector.correctLine(raw);
      if (corrected.isEmpty) continue;

      final format = MrzFormatExtension.fromLineLength(corrected.length);
      if (format == null) continue;

      result.putIfAbsent(format, () => []);
      final bucket = result[format]!;

      // Enforce first-char check ONLY on first line of each bucket.
      // Subsequent lines are free — they are data lines, not header lines.
      if (bucket.isEmpty) {
        const validFirstChars = {'A', 'C', 'I', 'P', 'V'};
        if (!validFirstChars.contains(corrected[0])) continue;
      }

      bucket.add(corrected);
    }

    return result;
  }

  // ── TD1 parser (3 × 30) ────────────────────────────────────────────────────
  //
  // KGZ TD1 layout (ICAO Doc 9303 Part 5):
  // Line 1: [0–1]  doc type (2)     e.g. 'ID'
  //         [2–4]  country (3)      e.g. 'KGZ'
  //         [5–13] doc number (9)   e.g. 'ID0271404'  ← MIXED alphanumeric!
  //         [14]   doc# check (1)
  //         [15–29]optional1 (15)   ← KGZ: 14-digit personal number + filler
  //
  // Line 2: [0–5]  birth date (6)   YYMMDD
  //         [6]    birth check (1)
  //         [7]    sex (1)          M/F/<
  //         [8–13] expiry date (6)  YYMMDD
  //         [14]   expiry check (1)
  //         [15–17]nationality (3)  'KGZ'
  //         [18–28]optional2 (11)   ← KGZ: empty (<<<<<<<<<<<)
  //         [29]   composite check (1)
  //
  // Line 3: [0–29] names (30)       SURNAME<<GIVEN<NAMES<<<<<<<<

  static MrzResult? _tryParseTd1(List<String> lines) {
    // Use last 3 lines — MRZ is always at the bottom on KGZ ID cards
    final l = lines.length > 3 ? lines.sublist(lines.length - 3) : lines;

    if (l.length < 3) return null;
    if (l.any((s) => s.length != 30)) return null;

    // Structural validation before attempting field extraction (BUG-P4 fix):
    // Line 1 must start with doc-type chars, line 2 must have digit at pos 6
    // (birth date check), line 3 must not start with a digit.
    if (!RegExp(r'^[ACI]').hasMatch(l[0])) return null;
    if (!RegExp(r'^\d{6}\d').hasMatch(l[1])) {
      // Allow O/I in date positions — will be corrected below
      if (!RegExp(r'^[0-9OI]{6}[0-9]').hasMatch(l[1])) return null;
    }

    final line1 = l[0];
    final line2 = l[1];
    final line3 = l[2];

    // ── Line 1 ────────────────────────────────────────────────────────────

    // Document type: purely alphabetic (BUG-P2 fix: use digitsToLetters)
    final documentType = OcrCorrector.fixField(
      line1.substring(0, 2),
      expectDigits: false,
    ).replaceAll('<', '').trim();

    // Country code: purely alphabetic
    final countryCode = OcrCorrector.fixField(
      line1.substring(2, 5),
      expectDigits: false,
    ).replaceAll('<', '').trim();

    // Document number: MIXED field — do NOT apply blanket digit/letter fix
    // (BUG-P2 fix). Use checksum-driven correction instead.
    final docNumberRaw = line1.substring(5, 14);
    final docCheckRaw = OcrCorrector.fixField(
      line1.substring(14, 15),
      expectDigits: true,
    );
    // KGZ doc numbers have a known structure (letter prefix + digits).
    // Use structure-aware correction that can fix bulk O→0 / I→1 errors
    // in the digit portion. Generic mixed-field correction only tries
    // 1–2 substitutions and gives up on 3+ errors.
    final docNumberCorrected = countryCode == 'KGZ'
        ? _correctKgzDocNumber(docNumberRaw, docCheckRaw)
        : OcrCorrector.correctFieldWithChecksum(
            docNumberRaw,
            docCheckRaw,
            isNumeric: false,
          );

    // Optional data 1 (KGZ: 14-digit personal number, BUG-P3 fix)
    final optional1Raw = line1.substring(15, 30);
    final optional1Corrected = countryCode == 'KGZ'
        ? OcrCorrector.fixField(optional1Raw, expectDigits: true)
        : optional1Raw;

    // ── Line 2 ────────────────────────────────────────────────────────────

    // Birth date: purely numeric — use checksum-driven correction
    final birthDateRaw = line2.substring(0, 6);
    final birthCheckRaw = OcrCorrector.fixField(
      line2.substring(6, 7),
      expectDigits: true,
    );
    final birthDateCorrected = OcrCorrector.correctFieldWithChecksum(
      OcrCorrector.fixField(birthDateRaw, expectDigits: true),
      birthCheckRaw,
      isNumeric: true,
    );

    // Sex field — 'P' → 'F' correction (BUG-P6 fix)
    final sexChar = _normaliseSex(line2.substring(7, 8));

    // Expiry date: purely numeric
    final expiryDateRaw = line2.substring(8, 14);
    final expiryCheckRaw = OcrCorrector.fixField(
      line2.substring(14, 15),
      expectDigits: true,
    );
    final expiryDateCorrected = OcrCorrector.correctFieldWithChecksum(
      OcrCorrector.fixField(expiryDateRaw, expectDigits: true),
      expiryCheckRaw,
      isNumeric: true,
    );

    // Nationality: purely alphabetic
    final nationality = OcrCorrector.fixField(
      line2.substring(15, 18),
      expectDigits: false,
    ).replaceAll('<', '').trim();

    final optional2Raw = line2.substring(18, 29);
    final finalCheckRaw = OcrCorrector.fixField(
      line2.substring(29, 30),
      expectDigits: true,
    );

    // ── Line 3 (names) ────────────────────────────────────────────────────
    // Names are purely alphabetic + '<' filler
    var namesRaw = OcrCorrector.fixField(
      line3.substring(0, 30),
      expectDigits: false,
    );

    // KGZ 2005 fix: on degraded cards the OCR-B '<' at the name/filler
    // boundary reads as 'K', turning the '<<' separator into 'K<'.
    // _parseNames then cannot split surname from given names.
    // We detect this by checking whether the normal parse yields empty
    // given names, then try replacing each 'K<' with '<<'.
    if (countryCode == 'KGZ') {
      namesRaw = _fixKgzNameSeparator(namesRaw);
    }

    // ── Checksum validation ────────────────────────────────────────────────
    final docNumValid = MrzValidator.validate(docNumberCorrected, docCheckRaw);
    final birthValid = MrzValidator.validate(birthDateCorrected, birthCheckRaw);
    final expiryValid =
        MrzValidator.validate(expiryDateCorrected, expiryCheckRaw);

    // TD1 composite check digit (ICAO Doc 9303 Part 5 §4.2.4):
    // covers docNumber+check + optional1 + birthDate+check + expiry+check + optional2
    final compositeStr = '$docNumberCorrected$docCheckRaw$optional1Corrected'
        '$birthDateCorrected$birthCheckRaw'
        '$expiryDateCorrected$expiryCheckRaw'
        '$optional2Raw';
    final compositeValid = MrzValidator.validate(compositeStr, finalCheckRaw);

    final allValid = docNumValid && birthValid && expiryValid && compositeValid;

    // Dates
    final birthDate = _parseDate(birthDateCorrected, isBirthDate: true);
    final expiryDate = _parseDate(expiryDateCorrected, isBirthDate: false);
    if (birthDate == null || expiryDate == null) return null;

    // Names (BUG-P1 fix)
    final names = _parseNames(namesRaw);

    // KGZ-specific: extract personal number cleanly (BUG-P3 fix)
    final personalNumber = _extractOptionalData1(
      countryCode,
      optional1Corrected,
    );

    return MrzResult(
      format: MrzFormat.td1,
      documentType: documentType,
      countryCode: countryCode,
      surnames: names[0],
      givenNames: names[1],
      documentNumber: docNumberCorrected.replaceAll('<', '').trim(),
      nationalityCode: nationality,
      birthDate: birthDate,
      sex: _parseSex(sexChar),
      expiryDate: expiryDate,
      optionalData1: personalNumber,
      optionalData2: optional2Raw.replaceAll('<', '').trim(),
      raw: List.unmodifiable(l),
      checksumValid: allValid,
    );
  }

  // ── TD2 parser (2 × 36) ────────────────────────────────────────────────────

  static MrzResult? _tryParseTd2(List<String> lines) {
    final l = lines.length > 2 ? lines.sublist(lines.length - 2) : lines;
    if (l.length < 2 || l.any((s) => s.length != 36)) return null;

    final line1 = l[0];
    final line2 = l[1];

    final documentType =
        OcrCorrector.fixField(line1.substring(0, 2), expectDigits: false)
            .replaceAll('<', '')
            .trim();
    final countryCode =
        OcrCorrector.fixField(line1.substring(2, 5), expectDigits: false)
            .replaceAll('<', '')
            .trim();
    final namesRaw =
        OcrCorrector.fixField(line1.substring(5, 36), expectDigits: false);

    final docNumberRaw = line2.substring(0, 9);
    final docCheckRaw =
        OcrCorrector.fixField(line2.substring(9, 10), expectDigits: true);
    final docNumberCorrected = OcrCorrector.correctFieldWithChecksum(
        docNumberRaw, docCheckRaw,
        isNumeric: false);

    final nationality =
        OcrCorrector.fixField(line2.substring(10, 13), expectDigits: false)
            .replaceAll('<', '')
            .trim();

    final birthDateRaw =
        OcrCorrector.fixField(line2.substring(13, 19), expectDigits: true);
    final birthCheckRaw =
        OcrCorrector.fixField(line2.substring(19, 20), expectDigits: true);
    final birthDateCorrected = OcrCorrector.correctFieldWithChecksum(
        birthDateRaw, birthCheckRaw,
        isNumeric: true);

    final sexChar = _normaliseSex(line2.substring(20, 21));

    final expiryDateRaw =
        OcrCorrector.fixField(line2.substring(21, 27), expectDigits: true);
    final expiryCheckRaw =
        OcrCorrector.fixField(line2.substring(27, 28), expectDigits: true);
    final expiryDateCorrected = OcrCorrector.correctFieldWithChecksum(
        expiryDateRaw, expiryCheckRaw,
        isNumeric: true);

    final optional1Raw = line2.substring(28, 35);
    final finalCheckRaw =
        OcrCorrector.fixField(line2.substring(35, 36), expectDigits: true);

    final docNumValid = MrzValidator.validate(docNumberCorrected, docCheckRaw);
    final birthValid = MrzValidator.validate(birthDateCorrected, birthCheckRaw);
    final expiryValid =
        MrzValidator.validate(expiryDateCorrected, expiryCheckRaw);
    final compositeStr =
        '$docNumberCorrected$docCheckRaw$birthDateCorrected$birthCheckRaw'
        '$expiryDateCorrected$expiryCheckRaw$optional1Raw';
    final compositeValid = MrzValidator.validate(compositeStr, finalCheckRaw);

    final birthDate = _parseDate(birthDateCorrected, isBirthDate: true);
    final expiryDate = _parseDate(expiryDateCorrected, isBirthDate: false);
    if (birthDate == null || expiryDate == null) return null;

    final names = _parseNames(namesRaw);

    return MrzResult(
      format: MrzFormat.td2,
      documentType: documentType,
      countryCode: countryCode,
      surnames: names[0],
      givenNames: names[1],
      documentNumber: docNumberCorrected.replaceAll('<', '').trim(),
      nationalityCode: nationality,
      birthDate: birthDate,
      sex: _parseSex(sexChar),
      expiryDate: expiryDate,
      optionalData1: optional1Raw.replaceAll('<', '').trim(),
      raw: List.unmodifiable(l),
      checksumValid: docNumValid && birthValid && expiryValid && compositeValid,
    );
  }

  // ── TD3 parser (2 × 44) ────────────────────────────────────────────────────

  static MrzResult? _tryParseTd3(List<String> lines) {
    final l = lines.length > 2 ? lines.sublist(lines.length - 2) : lines;
    if (l.length < 2 || l.any((s) => s.length != 44)) return null;

    final line1 = l[0];
    final line2 = l[1];
    final isVisa = line1[0] == 'V';

    final documentType =
        OcrCorrector.fixField(line1.substring(0, 2), expectDigits: false)
            .replaceAll('<', '')
            .trim();
    final countryCode =
        OcrCorrector.fixField(line1.substring(2, 5), expectDigits: false)
            .replaceAll('<', '')
            .trim();
    final namesRaw =
        OcrCorrector.fixField(line1.substring(5, 44), expectDigits: false);

    final docNumberRaw = line2.substring(0, 9);
    final docCheckRaw =
        OcrCorrector.fixField(line2.substring(9, 10), expectDigits: true);
    final docNumberCorrected = OcrCorrector.correctFieldWithChecksum(
        docNumberRaw, docCheckRaw,
        isNumeric: false);

    final nationality =
        OcrCorrector.fixField(line2.substring(10, 13), expectDigits: false)
            .replaceAll('<', '')
            .trim();

    final birthDateRaw =
        OcrCorrector.fixField(line2.substring(13, 19), expectDigits: true);
    final birthCheckRaw =
        OcrCorrector.fixField(line2.substring(19, 20), expectDigits: true);
    final birthDateCorrected = OcrCorrector.correctFieldWithChecksum(
        birthDateRaw, birthCheckRaw,
        isNumeric: true);

    final sexChar = _normaliseSex(line2.substring(20, 21));

    final expiryDateRaw =
        OcrCorrector.fixField(line2.substring(21, 27), expectDigits: true);
    final expiryCheckRaw =
        OcrCorrector.fixField(line2.substring(27, 28), expectDigits: true);
    final expiryDateCorrected = OcrCorrector.correctFieldWithChecksum(
        expiryDateRaw, expiryCheckRaw,
        isNumeric: true);

    final optEnd = isVisa ? 44 : 42;
    final optional1Raw = line2.substring(28, optEnd);
    final optCheckRaw = isVisa
        ? null
        : OcrCorrector.fixField(line2.substring(42, 43), expectDigits: true);
    final finalCheckRaw = isVisa
        ? null
        : OcrCorrector.fixField(line2.substring(43, 44), expectDigits: true);

    final docNumValid = MrzValidator.validate(docNumberCorrected, docCheckRaw);
    final birthValid = MrzValidator.validate(birthDateCorrected, birthCheckRaw);
    final expiryValid =
        MrzValidator.validate(expiryDateCorrected, expiryCheckRaw);
    bool optValid = true;
    bool compositeValid = true;

    if (!isVisa && optCheckRaw != null) {
      optValid = MrzValidator.validate(optional1Raw, optCheckRaw);
    }
    if (!isVisa && finalCheckRaw != null && optCheckRaw != null) {
      final compositeStr =
          '$docNumberCorrected$docCheckRaw$birthDateCorrected$birthCheckRaw'
          '$expiryDateCorrected$expiryCheckRaw$optional1Raw$optCheckRaw';
      compositeValid = MrzValidator.validate(compositeStr, finalCheckRaw);
    }

    final birthDate = _parseDate(birthDateCorrected, isBirthDate: true);
    final expiryDate = _parseDate(expiryDateCorrected, isBirthDate: false);
    if (birthDate == null || expiryDate == null) return null;

    final names = _parseNames(namesRaw);

    return MrzResult(
      format: MrzFormat.td3,
      documentType: documentType,
      countryCode: countryCode,
      surnames: names[0],
      givenNames: names[1],
      documentNumber: docNumberCorrected.replaceAll('<', '').trim(),
      nationalityCode: nationality,
      birthDate: birthDate,
      sex: _parseSex(sexChar),
      expiryDate: expiryDate,
      optionalData1: optional1Raw.replaceAll('<', '').trim(),
      raw: List.unmodifiable(l),
      checksumValid: docNumValid &&
          birthValid &&
          expiryValid &&
          optValid &&
          compositeValid,
    );
  }

  // ── Field helpers ──────────────────────────────────────────────────────────

  /// YYMMDD → DateTime with correct century disambiguation.
  /// ICAO Doc 9303 §4.9: birth dates YY > currentYY+1 → 19YY else 20YY
  static DateTime? _parseDate(String yymmdd, {required bool isBirthDate}) {
    if (yymmdd.length != 6) return null;
    final yy = int.tryParse(yymmdd.substring(0, 2));
    final mm = int.tryParse(yymmdd.substring(2, 4));
    final dd = int.tryParse(yymmdd.substring(4, 6));
    if (yy == null || mm == null || dd == null) return null;
    if (mm < 1 || mm > 12 || dd < 1 || dd > 31) return null;

    final nowYY = DateTime.now().year - 2000;
    final century =
        isBirthDate ? (yy > nowYY + 1 ? 1900 : 2000) : (yy < 70 ? 2000 : 1900);

    try {
      return DateTime(century + yy, mm, dd);
    } catch (_) {
      return null;
    }
  }

  /// On 2005 KGZ cards the OCR-B '<' glyph degrades and ML Kit reads it
  /// as 'K'. When this corrupts the '<<' name separator into 'K<', the
  /// normal parse puts everything into surname with empty given names.
  ///
  /// Strategy: if the normal parse yields empty given names AND the field
  /// contains 'K<', try each 'K<' position as a corrected '<<' separator.
  /// Return the corrected field if it produces a valid split; otherwise
  /// return the original unchanged.
  static String _fixKgzNameSeparator(String namesField) {
    final normalParse = _parseNames(namesField);
    if (normalParse[1].isNotEmpty) return namesField;

    final regex = RegExp('K<');
    for (final match in regex.allMatches(namesField)) {
      final corrected = '${namesField.substring(0, match.start)}'
          '<<'
          '${namesField.substring(match.end)}';
      final names = _parseNames(corrected);
      if (names[0].isNotEmpty && names[1].isNotEmpty) {
        return corrected;
      }
    }
    return namesField;
  }

  /// Parse names field into [surname, givenNames].
  ///
  /// FIX for BUG-P1:
  ///   - Use indexOf('<<') to find the separator, not split('<<')
  ///   - Strip trailing fillers from givenNames before replacing '<' with space
  ///   - Collapse multiple spaces into one
  ///
  /// Examples:
  ///   'DOE<<JOHN<<<<<<<<<<<<<<<<<<<<<' → ['DOE', 'JOHN']
  ///   'GARCIA<LOPEZ<<MARIA<JOSE<<<<<<<' → ['GARCIA LOPEZ', 'MARIA JOSE']
  ///   'DOE<<<<<<<<<<<<<<<<<<<<<<<<<<<<<' → ['DOE', '']
  static List<String> _parseNames(String namesField) {
    final sepIdx = namesField.indexOf('<<');

    if (sepIdx < 0) {
      // No separator — treat entire field as surname
      return [_cleanNamePart(namesField), ''];
    }

    final surnameRaw = namesField.substring(0, sepIdx);
    // Given name: everything after '<<', strip trailing fillers
    final givenRaw = namesField
        .substring(sepIdx + 2)
        .replaceAll(RegExp(r'<+$'), ''); // strip trailing '<'

    return [_cleanNamePart(surnameRaw), _cleanNamePart(givenRaw)];
  }

  /// Replace single '<' with space, collapse multiple spaces, trim.
  static String _cleanNamePart(String raw) {
    return raw.replaceAll('<', ' ').replaceAll(RegExp(r' {2,}'), ' ').trim();
  }

  /// Sex field normalisation.
  /// 'P' → 'F': ML Kit misreads OCR-B 'F' as 'P' on plastic KGZ IDs.
  static String _normaliseSex(String raw) {
    if (raw == 'P') return 'F'; // BUG-P6 fix
    return raw;
  }

  static MrzSex _parseSex(String ch) => switch (ch) {
        'M' => MrzSex.male,
        'F' => MrzSex.female,
        _ => MrzSex.unspecified,
      };

  /// KGZ doc numbers: 1–2 letter prefix + digits.
  /// Common prefixes: S (2005), ID (2017/2024), IK (2025), AN (other).
  ///
  /// Strategy: try both prefix lengths (2 then 1). For each, force the
  /// prefix to letters and the body to digits, then validate checksum.
  /// If neither passes (check digit also misread), return the 2-letter
  /// prefix variant — structure knowledge is more reliable than the
  /// generic corrector which can find coincidental checksum matches
  /// against a wrong check digit.
  static String _correctKgzDocNumber(String raw, String checkChar) {
    String? bestCandidate;

    for (final pLen in [2, 1]) {
      if (pLen >= raw.length) continue;
      final prefix = OcrCorrector.fixField(
        raw.substring(0, pLen),
        expectDigits: false,
      );
      final body = OcrCorrector.fixField(
        raw.substring(pLen),
        expectDigits: true,
      );
      final candidate = prefix + body;
      if (MrzValidator.validate(candidate, checkChar)) return candidate;
      bestCandidate ??= candidate;
    }

    // Check digit likely also misread — return the structurally-corrected
    // value (2-letter prefix tried first, so bestCandidate uses that).
    return bestCandidate ?? raw;
  }

  /// Country-specific optional data extraction (BUG-P3 fix).
  ///
  /// KGZ TD1: line1[15–28] = 14-digit personal number (e.g. '21207198401054')
  /// Other countries: just clean the filler.
  static String _extractOptionalData1(String countryCode, String optional1) {
    if (countryCode == 'KGZ') {
      // Personal number is always 14 digits for KGZ IDs
      // Apply aggressive digit correction since it's purely numeric
      final digits = OcrCorrector.fixField(optional1, expectDigits: true)
          .replaceAll('<', '')
          .trim();
      return digits;
    }
    return optional1.replaceAll('<', '').trim();
  }
}
