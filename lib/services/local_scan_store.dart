import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/mock_data.dart';

class LocalScanStore {
  LocalScanStore._(this._preferences);

  static const String _storageKey = 'soildex.scans.v1';
  static LocalScanStore? _instance;

  final SharedPreferences _preferences;

  static Future<LocalScanStore> initialize() async {
    final preferences = await SharedPreferences.getInstance();
    final store = LocalScanStore._(preferences);
    final storedScans = preferences.getString(_storageKey);

    if (storedScans != null) {
      final decoded = jsonDecode(storedScans) as List<dynamic>;
      sampleScans
        ..clear()
        ..addAll(
          decoded.map(
            (scan) => SoilScan.fromJson(Map<String, Object?>.from(scan as Map)),
          ),
        );
    }

    _instance = store;
    return store;
  }

  static LocalScanStore get instance {
    final store = _instance;
    if (store == null) {
      throw StateError('LocalScanStore must be initialized before use.');
    }
    return store;
  }

  Future<void> save(SoilScan scan) async {
    saveScan(scan);
    await _persist();
  }

  Future<void> markSynced(String id) async {
    final index = sampleScans.indexWhere((scan) => scan.id == id);
    if (index < 0) {
      throw StateError('Cannot mark unknown soil scan $id as synced.');
    }
    sampleScans[index] = sampleScans[index].copyWith(isSynced: true);
    await _persist();
  }

  List<SoilScan> get pendingScans => sampleScans
      .where((scan) => !scan.isSynced && scan.ownerId == currentUser.id)
      .toList(growable: false);

  Future<void> _persist() async {
    await _preferences.setString(
      _storageKey,
      jsonEncode(sampleScans.map((scan) => scan.toJson()).toList()),
    );
  }
}
