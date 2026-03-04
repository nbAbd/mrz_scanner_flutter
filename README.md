# mrz_scanner_flutter

A Flutter package for scanning and parsing **Machine Readable Zones (MRZ)** from identity documents using on-device OCR.

## Features

- **Manual photo capture** with camera preview, torch toggle, and gallery import
- **On-device OCR** via Google ML Kit — no server, no internet required
- **TD1** (ID cards, 3×30), **TD2** (travel docs, 2×36), **TD3** (passports, 2×44)
- **ICAO 9303 checksum validation** with automatic OCR error correction
- **Kyrgyzstan ID card support** — structure-aware correction for KGZ document numbers across all series (2005–2025)
- **Cyrillic homoglyph handling** — transliterates visually identical Cyrillic characters that OCR may introduce
- **Drop-in widgets** — `MrzCameraWidget` for the camera screen, `MrzResultDisplayWidget` for results, or `MrzScannerFlow` for the full flow
- **Modular** — use as a package dependency in any Flutter project

## Getting Started

### Installation

Add to your `pubspec.yaml`:

```yaml
dependencies:
  mrz_scanner_flutter:
    git:
      url: https://github.com/yourorg/mrz_scanner_flutter.git
```

### Platform Setup

#### Android

Add camera permission to `android/app/src/main/AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.CAMERA" />
```

Set minimum SDK version in `android/app/build.gradle`:

```groovy
minSdkVersion 21
```

#### iOS

Set the minimum deployment target to **15.5** in `ios/Podfile`:

```ruby
platform :ios, '15.5'
```

Add to `ios/Runner/Info.plist`:

```xml
<key>NSCameraUsageDescription</key>
<string>Camera access is needed to scan identity documents.</string>
<key>NSPhotoLibraryUsageDescription</key>
<string>Photo library access is needed to import document images.</string>
```

## Usage

### Quick Start — Full Flow Widget

The simplest integration. Provides camera → capture → result → confirm in one widget:

```dart
import 'package:mrz_scanner_flutter/mrz_scanner_flutter.dart';

Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) => MrzScannerFlow(
      format: MrzFormat.td1,
      onConfirm: (MrzResult result) {
        // Use the parsed MRZ data
        print(result.surnames);
        print(result.documentNumber);
        Navigator.pop(context, result);
      },
    ),
  ),
);
```

### Camera Widget Only

For custom UI integration, use `MrzCameraWidget` directly:

```dart
MrzCameraWidget(
  format: MrzFormat.td1,
  hintText: 'Align the MRZ zone within the frame',
  enableTorchButton: true,
  enableGalleryButton: true,
  onResult: (MrzResult result) {
    // Navigate to your own result screen
  },
)
```

### Parse MRZ Text Directly

If you already have MRZ text (e.g., from your own OCR):

```dart
import 'package:mrz_scanner_flutter/mrz_scanner_flutter.dart';

final result = MrzParser.parse([
  'I<UTOD231458907<<<<<<<<<<<<<<<',
  '7408122F1204159UTO<<<<<<<<<<<6',
  'ERIKSSON<<ANNA<MARIA<<<<<<<<<<',
]);

print(result.surnames);       // ERIKSSON
print(result.givenNames);     // ANNA MARIA
print(result.documentNumber); // D23145890
print(result.checksumValid);  // true
```

## MrzResult Fields

| Field             | Type       | Description                           |
|-------------------|------------|---------------------------------------|
| `format`          | `MrzFormat`| TD1, TD2, or TD3                      |
| `documentType`    | `String`   | Document type code (I, P, etc.)       |
| `countryCode`     | `String`   | Issuing country (3-letter ICAO code)  |
| `surnames`        | `String`   | Holder's surname(s)                   |
| `givenNames`      | `String`   | Holder's given name(s)                |
| `documentNumber`  | `String`   | Document number                       |
| `nationalityCode` | `String`   | Nationality (3-letter ICAO code)      |
| `birthDate`       | `DateTime` | Date of birth                         |
| `sex`             | `MrzSex`   | Male, female, or unspecified          |
| `expiryDate`      | `DateTime` | Document expiry date                  |
| `optionalData1`   | `String`   | Optional data field 1                 |
| `optionalData2`   | `String?`  | Optional data field 2 (TD1 only)      |
| `checksumValid`   | `bool`     | Whether all ICAO checksums passed     |
| `raw`             | `List<String>` | Original MRZ lines                |

## Running the Example

```bash
cd example
flutter pub get
flutter run
```

## Running Tests

```bash
flutter test
```

## Architecture

```
lib/
  mrz_scanner_flutter.dart    # Public API barrel export
  src/
    mrz_scanner.dart          # Camera control, OCR orchestration
    mrz_parser.dart           # MRZ line parsing, field extraction
    mrz_validator.dart        # ICAO checksum validation
    ocr_corrector.dart        # OCR error correction heuristics
    image_preprocessor.dart   # Contrast boost for difficult images
    mrz_camera_widget.dart    # Camera preview with overlay
    mrz_overlay_painter.dart  # MRZ alignment guide overlay
    mrz_result_display_widget.dart  # Result display card
    mrz_scanner_flow.dart     # Full camera→result flow widget
    mrz_result.dart           # Parsed MRZ data model
    mrz_format.dart           # TD1/TD2/TD3 format definitions
    scan_exception.dart       # Error types
example/
  lib/main.dart               # Example app
test/
  mrz_parser_test.dart        # Parser unit tests
  widget_test.dart            # Widget tests
```

## License

MIT
