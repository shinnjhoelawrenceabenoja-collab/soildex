import 'package:flutter/material.dart';

import '../models/mock_data.dart';
import 'dashboard_screen.dart';

const Color _forest = Color(0xFF1E5631);
const Color _canvas = Color(0xFFF5F6F1);
const Color _ink = Color(0xFF23332A);

/// Shows a soil reading, crop context, and plain-language next steps.
class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key, required this.scan});

  /// The reading this page was opened with.
  final SoilScan scan;

  void _backToDashboard(BuildContext context) {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute<void>(builder: (context) => const DashboardScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ranges = _cropRanges(scan.cropName);
    final advice = scan.remediationTip
        .split('\n')
        .map((line) => line.replaceFirst(RegExp(r'^Level \d+ - '), ''))
        .toList();

    return Scaffold(
      backgroundColor: _canvas,
      appBar: AppBar(
        backgroundColor: _canvas,
        surfaceTintColor: Colors.transparent,
        title: const Text('Soil reading'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              Text(
                'YOUR SOIL CHECK',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: const Color(0xFF4F8B47),
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                scan.cropName,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(color: _ink, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text('${formatScanDate(scan.scannedAt)}  ·  Cabadbaran City'),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: _forest,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        scan.cropRelativeGrade,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Crop soil health',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'General soil grade ${scan.generalGrade} · Crop fit ${scan.cropRelativeGrade}',
                            style: const TextStyle(
                              color: Color(0xFFE0EBDD),
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Grades use provisional ranges. Use a local soil test to confirm before applying amendments.',
                style: TextStyle(color: Color(0xFF59665D)),
              ),
              const SizedBox(height: 22),
              Text(
                'Your readings',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: _ink, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              _ReadingCard(
                label: 'Soil pH',
                value: scan.ph.toString(),
                range: ranges.ph,
                icon: Icons.science_outlined,
              ),
              _ReadingCard(
                label: 'Salts (EC)',
                value: '${scan.ec} dS/m',
                range: 'Lower is generally better',
                icon: Icons.bolt_outlined,
              ),
              _ReadingCard(
                label: 'Moisture',
                value: '${scan.moisture}%',
                range: ranges.moisture,
                icon: Icons.water_drop_outlined,
              ),
              _ReadingCard(
                label: 'Temperature',
                value: '${scan.temperature} °C',
                range: 'Broad guide: 18–36 °C',
                icon: Icons.thermostat_outlined,
              ),
              const SizedBox(height: 12),
              Card(
                color: Colors.white,
                child: ListTile(
                  leading: const Icon(Icons.landscape_outlined, color: _forest),
                  title: const Text('Soil texture'),
                  subtitle: Text(scan.visualSoilClass),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'A simple plan',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: _ink, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              for (var index = 0; index < advice.length; index++)
                _AdviceCard(number: '${index + 1}', text: advice[index]),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => _backToDashboard(context),
                style: FilledButton.styleFrom(
                  backgroundColor: _forest,
                  minimumSize: const Size.fromHeight(52),
                ),
                icon: const Icon(Icons.grid_view_rounded),
                label: const Text('Back to my fields'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

({String ph, String moisture}) _cropRanges(String crop) {
  switch (crop) {
    case 'Paddy Rice':
      return (ph: '5.5–6.5', moisture: '40–80%');
    case 'Cacao':
      return (ph: '6.0–7.0', moisture: '25–55%');
    case 'Banana':
      return (ph: '5.5–7.0', moisture: '30–60%');
    default:
      return (ph: '5.5–7.0', moisture: 'See local guidance');
  }
}

class _ReadingCard extends StatelessWidget {
  const _ReadingCard({
    required this.label,
    required this.value,
    required this.range,
    required this.icon,
  });

  final String label;
  final String value;
  final String range;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: _forest),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    range,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: const Color(0xFF66736A)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              value,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: _ink, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdviceCard extends StatelessWidget {
  const _AdviceCard({required this.number, required this.text});

  final String number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final separator = text.indexOf(':');
    final title = separator < 0 ? text : text.substring(0, separator);
    final detail = separator < 0 ? '' : text.substring(separator + 1).trim();
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 15,
              backgroundColor: const Color(0xFFE8F0E2),
              foregroundColor: _forest,
              child: Text(number, style: const TextStyle(fontSize: 13)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (detail.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(detail),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
