import 'package:flutter_test/flutter_test.dart';
import 'package:soildex/models/mock_data.dart';
import 'package:soildex/services/local_scan_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('diagnostics return dual S grades for in-range soil', () {
    final scan = diagnoseScan(
      cropName: 'Paddy Rice',
      ph: 6,
      ec: 0.8,
      moisture: 50,
      temperature: 28,
      photoCaptured: false,
    );

    expect(scan.generalGrade, 'S');
    expect(scan.cropRelativeGrade, 'S');
    expect(scan.visualSoilClass, 'Not captured');
  });

  test('photo capture never fabricates a soil texture prediction', () {
    final scan = diagnoseScan(
      cropName: 'Cacao',
      ph: 6.5,
      ec: 0.8,
      moisture: 40,
      temperature: 28,
      photoCaptured: true,
    );

    expect(scan.visualSoilClass, 'Not classified (CNN model unavailable)');
  });

  test('out-of-range readings receive the lowest grades', () {
    final scan = diagnoseScan(
      cropName: 'Paddy Rice',
      ph: 2,
      ec: 10,
      moisture: 5,
      temperature: 55,
      photoCaptured: false,
    );

    expect(scan.generalGrade, 'D');
    expect(scan.cropRelativeGrade, 'D');
  });

  test(
    'offline scans persist and leave the sync queue when acknowledged',
    () async {
      SharedPreferences.setMockInitialValues({});
      sampleScans.clear();
      final store = await LocalScanStore.initialize();
      final scan = diagnoseScan(
        cropName: 'Banana',
        ph: 6,
        ec: 0.8,
        moisture: 45,
        temperature: 28,
        photoCaptured: false,
      );

      await store.save(scan);
      expect(store.pendingScans, hasLength(1));

      await store.markSynced(scan.id);
      expect(store.pendingScans, isEmpty);

      await LocalScanStore.initialize();
      expect(sampleScans.single.id, scan.id);
      expect(sampleScans.single.isSynced, isTrue);
    },
  );

  test('offline scans are queued only for the signed-in account', () async {
    SharedPreferences.setMockInitialValues({});
    sampleScans.clear();
    final previousUser = currentUser;
    addTearDown(() {
      currentUser = previousUser;
      sampleScans.clear();
    });
    final store = await LocalScanStore.initialize();

    currentUser = const AppUser(
      id: 'user-one',
      name: 'User One',
      email: 'one@example.test',
      role: 'user',
    );
    final firstScan = diagnoseScan(
      cropName: 'Paddy Rice',
      ph: 6,
      ec: 0.8,
      moisture: 50,
      temperature: 28,
      photoCaptured: false,
    );
    await store.save(firstScan);

    currentUser = const AppUser(
      id: 'user-two',
      name: 'User Two',
      email: 'two@example.test',
      role: 'user',
    );
    final secondScan = diagnoseScan(
      cropName: 'Cacao',
      ph: 6.5,
      ec: 0.8,
      moisture: 40,
      temperature: 28,
      photoCaptured: false,
    );
    await store.save(secondScan);
    expect(store.pendingScans.map((scan) => scan.id), [secondScan.id]);

    currentUser = const AppUser(
      id: 'user-one',
      name: 'User One',
      email: 'one@example.test',
      role: 'user',
    );
    expect(store.pendingScans.map((scan) => scan.id), [firstScan.id]);
  });
}
