## 1.0.0

- Initial open-source release
- Manual photo capture with camera preview and torch toggle
- Gallery image import
- On-device OCR via Google ML Kit text recognition
- TD1, TD2, TD3 MRZ format parsing per ICAO Doc 9303
- ICAO checksum validation with automatic OCR error correction
- Kyrgyzstan ID card support (2005–2025 series) with structure-aware document number correction
- Cyrillic homoglyph transliteration for multi-script documents
- Two-pass OCR strategy (original + contrast-boosted) for difficult images
- Drop-in widgets: `MrzCameraWidget`, `MrzResultDisplayWidget`, `MrzScannerFlow`
- Inline error display with retry flow
