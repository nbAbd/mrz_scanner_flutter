import 'package:flutter/material.dart';
import 'package:mrz_scanner_flutter/mrz_scanner_flutter.dart';

void main() => runApp(const ExampleApp());

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MRZ Scanner Example',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00E5FF),
          brightness: Brightness.dark,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

// ── Home screen ──────────────────────────────────────────────────────────────

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.document_scanner_outlined,
                  size: 80, color: Color(0xFF00E5FF)),
              const SizedBox(height: 24),
              Text(
                'MRZ Scanner',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Scan passports, ID cards, and travel documents',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54),
              ),
              const SizedBox(height: 48),

              // ── Passport (TD3) ───────────────────────────────────────
              _ScanButton(
                label: 'Scan Passport (TD3)',
                icon: Icons.book_outlined,
                format: MrzFormat.td3,
                hint: 'Align the photo page within the frame',
                onTap: () => _openScanner(context, MrzFormat.td3,
                    'Align the photo page within the frame'),
              ),
              const SizedBox(height: 16),

              // ── ID Card (TD1) ────────────────────────────────────────
              _ScanButton(
                label: 'Scan ID Card (TD1)',
                icon: Icons.credit_card_outlined,
                format: MrzFormat.td1,
                hint: 'Align the back of your ID card within the frame',
                onTap: () => _openScanner(context, MrzFormat.td1,
                    'Align the back of your ID card within the frame'),
              ),
              const SizedBox(height: 16),

              // ── TD2 ──────────────────────────────────────────────────
              _ScanButton(
                label: 'Scan TD2 Document',
                icon: Icons.badge_outlined,
                format: MrzFormat.td2,
                hint: 'Align your travel document within the frame',
                onTap: () => _openScanner(context, MrzFormat.td2,
                    'Align your travel document within the frame'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openScanner(BuildContext context, MrzFormat format, String hint) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ScannerScreen(format: format, hint: hint),
      ),
    );
  }
}

class _ScanButton extends StatelessWidget {
  const _ScanButton({
    required this.label,
    required this.icon,
    required this.format,
    required this.onTap,
    this.hint,
  });

  final String label;
  final IconData icon;
  final MrzFormat format;
  final String? hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        icon: Icon(icon),
        label: Text(label),
        onPressed: onTap,
      ),
    );
  }
}

// ── Scanner screen ────────────────────────────────────────────────────────────

class ScannerScreen extends StatelessWidget {
  const ScannerScreen({super.key, required this.format, this.hint});

  final MrzFormat format;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text(format.label),
      ),
      body: MrzCameraWidget(
        format: format,
        hintText: hint ?? 'Align the MRZ zone within the frame',
        enableTorchButton: true,
        enableGalleryButton: true,
        onResult: (MrzResult result) {
          Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ResultScreen(result: result),
            ),
          );
        },
      ),
    );
  }
}

// ── Result screen ─────────────────────────────────────────────────────────────

class ResultScreen extends StatelessWidget {
  const ResultScreen({super.key, required this.result});

  final MrzResult result;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan Result')),
      body: SingleChildScrollView(
        child: MrzResultDisplayWidget(
          result: result,
          onScanAgain: () => Navigator.pop(context),
          onConfirm: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Confirmed! Integrate your logic here.')),
            );
            Navigator.popUntil(context, (route) => route.isFirst);
          },
        ),
      ),
    );
  }
}
