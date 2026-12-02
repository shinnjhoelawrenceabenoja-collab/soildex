import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/mock_data.dart';
import 'auth_service.dart';
import 'local_scan_store.dart';

const String _apiBaseUrl = String.fromEnvironment(
  'SOILDEX_API_URL',
  defaultValue: 'http://localhost:8000',
);

Future<List<SoilScan>> fetchAnalysisLogs() async {
  final token = AuthService.accessToken;
  if (token == null) {
    throw StateError('Sign in before loading saved soil readings.');
  }
  final response = await http
      .get(
        Uri.parse('$_apiBaseUrl/analysis-logs'),
        headers: {'Authorization': 'Bearer $token'},
      )
      .timeout(const Duration(seconds: 10));

  if (response.statusCode != 200) {
    throw StateError(
      'SoilDex API could not load soil readings '
      '(${response.statusCode}): ${response.body}',
    );
  }
  final decoded = jsonDecode(response.body);
  if (decoded is! List) {
    throw const FormatException('SoilDex API returned an invalid log list.');
  }
  return decoded
      .map((item) {
        final log = Map<String, Object?>.from(item as Map);
        return SoilScan(
          id: log['id']! as String,
          cropName: log['crop_name'] as String? ?? 'Soil sample',
          ph: (log['ph']! as num).toDouble(),
          ec: (log['ec']! as num).toDouble(),
          moisture: (log['moisture']! as num).toDouble(),
          temperature: (log['temperature']! as num).toDouble(),
          visualSoilClass:
              log['visual_soil_class'] as String? ?? 'Not classified',
          generalGrade: log['general_grade']! as String,
          cropRelativeGrade: log['crop_relative_grade'] as String? ?? '—',
          remediationTip: 'Review this reading with local soil-test guidance before applying amendments.',
          scannedAt: DateTime.parse(log['scanned_at']! as String),
          isSynced: true,
        );
      })
      .toList(growable: false);
}

Future<void> syncPendingScans() async {
  for (final scan in LocalScanStore.instance.pendingScans) {
    final token = AuthService.accessToken;
    final response = await http
        .post(
          Uri.parse('$_apiBaseUrl/analysis-logs'),
          headers: {
            'Content-Type': 'application/json',
            if (token != null) 'Authorization': 'Bearer $token',
          },
          body: jsonEncode(scan.toJson()),
        )
        .timeout(const Duration(seconds: 10));

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw StateError(
        'SoilDex API rejected scan ${scan.id} '
        '(${response.statusCode}): ${response.body}',
      );
    }
    await LocalScanStore.instance.markSynced(scan.id);
  }
}
