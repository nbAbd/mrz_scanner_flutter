import 'package:flutter/material.dart';
import 'mrz_format.dart';
import 'mrz_result.dart';

/// A ready-to-use card widget that displays all fields of an [MrzResult].
///
/// Provides a clean, structured layout suitable for displaying directly
/// after a successful scan. Includes checksum status indicator.
///
/// ```dart
/// MrzResultDisplayWidget(result: mrzResult)
/// ```
class MrzResultDisplayWidget extends StatelessWidget {
  const MrzResultDisplayWidget({
    super.key,
    required this.result,
    this.onScanAgain,
    this.onConfirm,
    this.cardColor,
    this.labelColor,
    this.valueColor,
  });

  final MrzResult result;

  /// Optional callback for a 'Scan Again' / Retry button. If null the button is hidden.
  final VoidCallback? onScanAgain;

  /// Optional callback for 'Confirm' (e.g. for module integration). If null the button is hidden.
  final VoidCallback? onConfirm;

  final Color? cardColor;
  final Color? labelColor;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lColor = labelColor ?? theme.colorScheme.onSurfaceVariant;
    final vColor = valueColor ?? theme.colorScheme.onSurface;

    return Card(
      color: cardColor ?? theme.colorScheme.surface,
      margin: const EdgeInsets.all(16),
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Header ────────────────────────────────────────────────────
            Row(
              children: [
                const Icon(Icons.badge_outlined, size: 28),
                const SizedBox(width: 10),
                Text(
                  result.format.label,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                _ChecksumBadge(valid: result.checksumValid),
              ],
            ),

            const Divider(height: 28),

            // ── Fields ─────────────────────────────────────────────────────
            _Field('Document Type', result.documentType, lColor, vColor),
            _Field('Country', result.countryCode, lColor, vColor),
            _Field('Nationality', result.nationalityCode, lColor, vColor),
            _Field('Surnames', result.surnames, lColor, vColor),
            _Field('Given Names', result.givenNames, lColor, vColor),
            _Field('Document No.', result.documentNumber, lColor, vColor),
            _Field(
              'Date of Birth',
              _fmtDate(result.birthDate),
              lColor,
              vColor,
            ),
            _Field('Sex', _fmtSex(result.sex), lColor, vColor),
            _Field(
              'Expiry Date',
              _fmtDate(result.expiryDate),
              lColor,
              result.isExpired() ? Colors.red : vColor,
            ),
            if (result.optionalData1.isNotEmpty)
              _Field('Optional Data', result.optionalData1, lColor, vColor),
            if (result.optionalData2 != null &&
                result.optionalData2!.isNotEmpty)
              _Field('Optional Data 2', result.optionalData2!, lColor, vColor),

            // ── Actions: Retry / Confirm ───────────────────────────────────
            if (onScanAgain != null || onConfirm != null) ...[
              const SizedBox(height: 20),
              Row(
                children: [
                  if (onScanAgain != null)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onScanAgain,
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('Retry'),
                      ),
                    ),
                  if (onScanAgain != null && onConfirm != null)
                    const SizedBox(width: 12),
                  if (onConfirm != null)
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: onConfirm,
                        icon: const Icon(Icons.check),
                        label: const Text('Confirm'),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _fmtDate(DateTime dt) => '${dt.day.toString().padLeft(2, '0')}/'
      '${dt.month.toString().padLeft(2, '0')}/'
      '${dt.year}';

  static String _fmtSex(MrzSex sex) => switch (sex) {
        MrzSex.male => 'Male',
        MrzSex.female => 'Female',
        MrzSex.unspecified => 'Unspecified',
      };
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value, this.labelColor, this.valueColor);

  final String label;
  final String value;
  final Color labelColor;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: labelColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              style: TextStyle(
                fontSize: 14,
                color: valueColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChecksumBadge extends StatelessWidget {
  const _ChecksumBadge({required this.valid});
  final bool valid;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: valid
            ? Colors.green.withValues(alpha: 0.15)
            : Colors.orange.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: valid ? Colors.green : Colors.orange,
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            valid ? Icons.verified_outlined : Icons.warning_amber_outlined,
            size: 14,
            color: valid ? Colors.green : Colors.orange,
          ),
          const SizedBox(width: 4),
          Text(
            valid ? 'Valid' : 'Check ⚠',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: valid ? Colors.green : Colors.orange,
            ),
          ),
        ],
      ),
    );
  }
}
