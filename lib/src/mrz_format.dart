/// ICAO Doc 9303 MRZ format identifiers.
enum MrzFormat {
  /// TD1 — 3 lines × 30 characters. Used for ID cards (e.g. Belgian eID,
  /// US Green Card). Document type field starts with I, A, or C.
  td1,

  /// TD2 — 2 lines × 36 characters. Official travel documents, some older
  /// national ID cards. Rarely issued today.
  td2,

  /// TD3 — 2 lines × 44 characters. Standard passport booklet format.
  /// Also used for some visas (type V). Most common format worldwide.
  td3,
}

extension MrzFormatExtension on MrzFormat {
  /// Number of MRZ lines this format requires.
  int get lineCount => switch (this) {
        MrzFormat.td1 => 3,
        MrzFormat.td2 => 2,
        MrzFormat.td3 => 2,
      };

  /// Number of characters per line.
  int get lineLength => switch (this) {
        MrzFormat.td1 => 30,
        MrzFormat.td2 => 36,
        MrzFormat.td3 => 44,
      };

  /// Human-readable label.
  String get label => switch (this) {
        MrzFormat.td1 => 'TD1 (ID Card)',
        MrzFormat.td2 => 'TD2 (Travel Document)',
        MrzFormat.td3 => 'TD3 (Passport)',
      };

  /// Infer format from line length. Returns null if unrecognised.
  static MrzFormat? fromLineLength(int length) => switch (length) {
        30 => MrzFormat.td1,
        36 => MrzFormat.td2,
        44 => MrzFormat.td3,
        _ => null,
      };
}
