import 'package:flutter/foundation.dart';

import 'mrz_format.dart';

/// Sex as encoded in the MRZ sex field (ICAO Doc 9303).
enum MrzSex {
  /// Field contains 'M'.
  male,

  /// Field contains 'F'.
  female,

  /// Field contains '<' or 'X' — unspecified / not stated.
  unspecified,
}

/// Fully parsed, validated result from an MRZ scan.
///
/// All string fields are trimmed and have filler characters (`<`) removed.
/// Date fields are typed [DateTime]. The [raw] field preserves the original
/// OCR lines for debugging.
@immutable
class MrzResult {
  const MrzResult({
    required this.format,
    required this.documentType,
    required this.countryCode,
    required this.surnames,
    required this.givenNames,
    required this.documentNumber,
    required this.nationalityCode,
    required this.birthDate,
    required this.sex,
    required this.expiryDate,
    required this.optionalData1,
    this.optionalData2,
    required this.raw,
    required this.checksumValid,
  });

  /// Which ICAO format this result was parsed from.
  final MrzFormat format;

  /// Document type code (e.g. 'P' for passport, 'I' for ID card).
  final String documentType;

  /// 3-letter ISO 3166-1 alpha-3 issuing country code.
  final String countryCode;

  /// Primary identifier — family name(s).
  final String surnames;

  /// Secondary identifier — given name(s).
  final String givenNames;

  /// Document number (alphanumeric, up to 9 chars for TD3/TD2; longer for TD1).
  final String documentNumber;

  /// 3-letter nationality country code.
  final String nationalityCode;

  /// Holder's date of birth. Year is disambiguated against current year.
  final DateTime birthDate;

  /// Holder's sex.
  final MrzSex sex;

  /// Document expiry date.
  final DateTime expiryDate;

  /// Optional data field 1 (personal number or empty).
  final String optionalData1;

  /// Optional data field 2 — only present in TD1.
  final String? optionalData2;

  /// The raw OCR lines that produced this result, for debugging.
  final List<String> raw;

  /// Whether all mandatory checksums passed. A false value means the document
  /// was decoded but one or more check digits did not match — treat with care.
  final bool checksumValid;

  // ── Derived helpers ────────────────────────────────────────────────────────

  /// Full name combining given names and surnames.
  String get fullName => '$surnames $givenNames'.trim();

  /// Whether the document has expired relative to [now].
  bool isExpired([DateTime? now]) => expiryDate.isBefore(now ?? DateTime.now());

  // ── Serialisation ──────────────────────────────────────────────────────────

  Map<String, dynamic> toJson() => {
        'format': format.name,
        'documentType': documentType,
        'countryCode': countryCode,
        'surnames': surnames,
        'givenNames': givenNames,
        'documentNumber': documentNumber,
        'nationalityCode': nationalityCode,
        'birthDate': birthDate.toIso8601String(),
        'sex': sex.name,
        'expiryDate': expiryDate.toIso8601String(),
        'optionalData1': optionalData1,
        'optionalData2': optionalData2,
        'raw': raw,
        'checksumValid': checksumValid,
      };

  factory MrzResult.fromJson(Map<String, dynamic> json) => MrzResult(
        format: MrzFormat.values.byName(json['format'] as String),
        documentType: json['documentType'] as String,
        countryCode: json['countryCode'] as String,
        surnames: json['surnames'] as String,
        givenNames: json['givenNames'] as String,
        documentNumber: json['documentNumber'] as String,
        nationalityCode: json['nationalityCode'] as String,
        birthDate: DateTime.parse(json['birthDate'] as String),
        sex: MrzSex.values.byName(json['sex'] as String),
        expiryDate: DateTime.parse(json['expiryDate'] as String),
        optionalData1: json['optionalData1'] as String,
        optionalData2: json['optionalData2'] as String?,
        raw: List<String>.from(json['raw'] as List),
        checksumValid: json['checksumValid'] as bool,
      );

  @override
  String toString() => '''
MrzResult(
  format       : ${format.label}
  documentType : $documentType
  country      : $countryCode
  name         : $fullName
  docNumber    : $documentNumber
  nationality  : $nationalityCode
  birthDate    : ${birthDate.toIso8601String().split('T').first}
  sex          : ${sex.name}
  expiryDate   : ${expiryDate.toIso8601String().split('T').first}
  optional1    : $optionalData1
  optional2    : $optionalData2
  checksumOK   : $checksumValid
)''';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MrzResult &&
          format == other.format &&
          documentNumber == other.documentNumber &&
          birthDate == other.birthDate &&
          expiryDate == other.expiryDate;

  @override
  int get hashCode =>
      Object.hash(format, documentNumber, birthDate, expiryDate);
}
