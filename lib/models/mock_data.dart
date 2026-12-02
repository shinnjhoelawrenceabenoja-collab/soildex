import 'package:uuid/uuid.dart';

// SoilDex user and scan models.

/// A registered SoilDex account and its database-assigned identity.
class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
  });

  final String id;
  final String name;
  final String email;
  final String role;
}

/// One soil reading, either a sample or a scan the user just ran.
///
/// [ph] is acidity (7 is neutral). [ec] is electrical conductivity in dS/m,
/// which we use as a simple measure of salts in the soil.
class SoilScan {
  SoilScan({
    String? id,
    required this.cropName,
    required this.ph,
    required this.ec,
    required this.moisture,
    required this.temperature,
    required this.visualSoilClass,
    required this.generalGrade,
    required this.cropRelativeGrade,
    required this.remediationTip,
    required this.scannedAt,
    this.ownerId,
    this.isSynced = false,
    this.latitude,
    this.longitude,
  }) : id = id ?? const Uuid().v4();

  final String id;
  final String cropName;
  final double ph;
  final double ec;
  final double moisture;
  final double temperature;

  /// Texture returned by the image classifier, or an explicit unavailable state.
  final String visualSoilClass;

  /// How healthy the soil looks on its own, ignoring the crop.
  final String generalGrade;

  /// How well this soil fits the chosen crop.
  final String cropRelativeGrade;

  /// Short plain-language advice for the farmer.
  final String remediationTip;

  final DateTime scannedAt;
  final String? ownerId;
  final bool isSynced;
  final double? latitude;
  final double? longitude;

  SoilScan copyWith({bool? isSynced}) {
    return SoilScan(
      id: id,
      cropName: cropName,
      ph: ph,
      ec: ec,
      moisture: moisture,
      temperature: temperature,
      visualSoilClass: visualSoilClass,
      generalGrade: generalGrade,
      cropRelativeGrade: cropRelativeGrade,
      remediationTip: remediationTip,
      scannedAt: scannedAt,
      ownerId: ownerId,
      isSynced: isSynced ?? this.isSynced,
      latitude: latitude,
      longitude: longitude,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'crop_name': cropName,
    'ph': ph,
    'ec': ec,
    'moisture': moisture,
    'temperature': temperature,
    'visual_soil_class': visualSoilClass,
    'general_grade': generalGrade,
    'crop_relative_grade': cropRelativeGrade,
    'remediation_tip': remediationTip,
    'scanned_at': scannedAt.toUtc().toIso8601String(),
    'owner_id': ownerId,
    'is_synced': isSynced,
    'latitude': latitude,
    'longitude': longitude,
  };

  factory SoilScan.fromJson(Map<String, Object?> json) {
    return SoilScan(
      id: json['id']! as String,
      cropName: json['crop_name']! as String,
      ph: (json['ph']! as num).toDouble(),
      ec: (json['ec']! as num).toDouble(),
      moisture: (json['moisture']! as num).toDouble(),
      temperature: (json['temperature']! as num).toDouble(),
      visualSoilClass: json['visual_soil_class']! as String,
      generalGrade: json['general_grade']! as String,
      cropRelativeGrade: json['crop_relative_grade']! as String,
      remediationTip: json['remediation_tip']! as String,
      scannedAt: DateTime.parse(json['scanned_at']! as String),
      ownerId: json['owner_id'] as String?,
      isSynced: json['is_synced'] as bool? ?? false,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
    );
  }
}

/// Self-service roles. Admin accounts must be assigned by an administrator.
const List<String> userRoles = <String>['user', 'agronomist'];

/// Choices shown in the scan screen dropdown.
const List<String> targetCrops = <String>['Paddy Rice', 'Cacao', 'Banana'];

/// Replaced with the authenticated account after sign-in.
AppUser currentUser = const AppUser(
  id: '',
  name: 'SoilDex user',
  email: '',
  role: 'user',
);

/// Newest scans first. This list is restored from local storage at startup.
final List<SoilScan> sampleScans = <SoilScan>[];

/// Scans that belong to the currently signed-in account on this device.
List<SoilScan> get currentUserScans => sampleScans
    .where((scan) => scan.ownerId == currentUser.id)
    .toList(growable: false);

/// Adds a scan to the in-memory list. [LocalScanStore] persists it to disk.
void saveScan(SoilScan scan) {
  sampleScans.insert(0, scan);
}

/// Builds grades and a tip from the numbers typed on the scan screen.
///
/// Uses provisional tolerance ranges until locally validated crop baselines
/// are loaded from the backend.
SoilScan diagnoseScan({
  required String cropName,
  required double ph,
  required double ec,
  required double moisture,
  required double temperature,
  required bool photoCaptured,
  DateTime? scannedAt,
}) {
  return SoilScan(
    cropName: cropName,
    ph: ph,
    ec: ec,
    moisture: moisture,
    temperature: temperature,
    visualSoilClass: photoCaptured
        ? 'Not classified (CNN model unavailable)'
        : 'Not captured',
    generalGrade: _generalGrade(
      ph: ph,
      ec: ec,
      moisture: moisture,
      temperature: temperature,
    ),
    cropRelativeGrade: _cropRelativeGrade(
      cropName: cropName,
      ph: ph,
      ec: ec,
      moisture: moisture,
      temperature: temperature,
    ),
    remediationTip: _remediationTip(
      cropName: cropName,
      ph: ph,
      ec: ec,
      moisture: moisture,
    ),
    scannedAt: scannedAt ?? DateTime.now(),
    ownerId: currentUser.id,
  );
}

/// Turns a date into text like "24 Nov 2026" without an extra package.
String formatScanDate(DateTime date) {
  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}

/// Scores pH, salts, moisture, and temperature on a provisional baseline.
String _generalGrade({
  required double ph,
  required double ec,
  required double moisture,
  required double temperature,
}) {
  final matches = [
    ph >= 5.5 && ph <= 7.5,
    ec <= 2.0,
    moisture >= 15 && moisture <= 80,
    temperature >= 18 && temperature <= 36,
  ].where((withinRange) => withinRange).length;
  return _gradeFromMatches(matches);
}

/// Compares the reading with a rough comfort range for the chosen crop.
String _cropRelativeGrade({
  required String cropName,
  required double ph,
  required double ec,
  required double moisture,
  required double temperature,
}) {
  final double phMin;
  final double phMax;
  final double moistureMin;
  final double moistureMax;
  if (cropName == 'Paddy Rice') {
    phMin = 5.5;
    phMax = 6.5;
    moistureMin = 40;
    moistureMax = 80;
  } else if (cropName == 'Cacao') {
    phMin = 6.0;
    phMax = 7.0;
    moistureMin = 25;
    moistureMax = 55;
  } else if (cropName == 'Banana') {
    phMin = 5.5;
    phMax = 7.0;
    moistureMin = 30;
    moistureMax = 60;
  } else {
    phMin = 5.5;
    phMax = 7.0;
    moistureMin = 20;
    moistureMax = 70;
  }

  final matches = [
    ph >= phMin && ph <= phMax,
    ec <= 1.5,
    moisture >= moistureMin && moisture <= moistureMax,
    temperature >= 18 && temperature <= 36,
  ].where((withinRange) => withinRange).length;
  return _gradeFromMatches(matches);
}

String _gradeFromMatches(int matches) {
  return const ['D', 'C', 'B', 'A', 'S'][matches];
}

/// Picks one piece of advice from the reading that most needs attention.
String _remediationTip({
  required String cropName,
  required double ph,
  required double ec,
  required double moisture,
}) {
  String finding;
  String action;
  if (ph < 5.5) {
    finding = 'Soil pH is below the provisional range for $cropName.';
    action = 'Ask an extension worker to confirm a lime recommendation before applying amendments.';
  } else if (ph > 7.5) {
    finding = 'Soil pH is above the provisional range for $cropName.';
    action = 'Ask an extension worker to confirm a suitable correction plan before changing soil chemistry.';
  } else if (ec > 2.0) {
    finding = 'Electrical conductivity is elevated for $cropName.';
    action = 'Check irrigation-water quality and field drainage with an extension worker before leaching.';
  } else if (moisture < 20) {
    finding = 'Soil moisture is low for $cropName.';
    action = 'Review irrigation and mulch practices, then recheck the reading.';
  } else if (moisture > 80 && cropName != 'Paddy Rice') {
    finding = 'Soil moisture is high for $cropName.';
    action = 'Check field drainage and recheck before changing irrigation.';
  } else {
    finding = 'Readings are within broad provisional ranges for $cropName.';
    action = 'Continue monitoring and confirm amendments with local soil-test guidance.';
  }

  return 'Level 1 - Finding: $finding\n'
      'Level 2 - Next step: $action\n'
      'Level 3 - Quantitative dose: Not calculated until crop baselines and local soil-test data are verified.';
}
