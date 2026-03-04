/// Typed exception hierarchy for MRZ scanning failures.
///
/// Consumers should catch [ScanException] and inspect [code] to decide
/// whether to retry, show a user-facing message, or escalate.
class ScanException implements Exception {
  const ScanException(this.code, this.message, {this.cause});

  /// Machine-readable failure category.
  final ScanErrorCode code;

  /// Human-readable description — safe to display in debug UI.
  final String message;

  /// Underlying exception, if any.
  final Object? cause;

  @override
  String toString() => 'ScanException(${code.name}): $message'
      '${cause != null ? '\n  caused by: $cause' : ''}';
}

/// Enumeration of all distinct failure modes.
enum ScanErrorCode {
  /// Camera permission was denied by the user.
  cameraPermissionDenied,

  /// No camera was found on the device.
  noCameraAvailable,

  /// Camera initialisation failed (hardware error).
  cameraInitFailed,

  /// ML Kit text recogniser failed to process the image.
  ocrFailed,

  /// OCR succeeded but no MRZ-like lines were found in the output.
  noMrzDetected,

  /// MRZ lines were found but line lengths are inconsistent or unrecognised.
  invalidMrzFormat,

  /// Parsing failed: one or more mandatory checksums did not match.
  checksumMismatch,

  /// A date field could not be parsed into a valid [DateTime].
  invalidDate,

  /// The provided image file does not exist or cannot be read.
  imageReadFailed,

  /// An unexpected internal error occurred.
  unknown,
}
