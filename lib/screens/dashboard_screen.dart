import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

import '../models/mock_data.dart';
import '../services/analysis_api.dart';
import '../services/auth_service.dart';
import '../services/local_scan_store.dart';
import 'login_screen.dart';
import 'report_screen.dart';
import 'scan_screen.dart';

const Color _forest = Color(0xFF1E5631);
const Color _leaf = Color(0xFF4F8B47);
const Color _canvas = Color(0xFFF5F6F1);
const Color _ink = Color(0xFF23332A);

/// Home screen after sign-in, with farmer plots and crop guidance.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  final TextEditingController _searchController = TextEditingController();
  bool _isSyncing = false;
  bool _isLoadingLogs = false;
  String? _syncMessage;
  String? _logLoadError;
  List<SoilScan> _remoteScans = const [];
  int _selectedTab = 0;
  String _plotSearch = '';

  @override
  void initState() {
    super.initState();
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((
      results,
    ) {
      if (results.any((result) => result != ConnectivityResult.none)) {
        _syncPendingScans();
        _loadRemoteScans();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncPendingScans();
      _loadRemoteScans();
    });
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _syncPendingScans() async {
    if (!mounted ||
        _isSyncing ||
        LocalScanStore.instance.pendingScans.isEmpty) {
      return;
    }
    setState(() {
      _isSyncing = true;
      _syncMessage = null;
    });
    try {
      await syncPendingScans();
      if (mounted) {
        setState(() => _syncMessage = 'Offline scans synced.');
        _loadRemoteScans();
      }
    } on Exception catch (error) {
      if (mounted) {
        setState(() => _syncMessage = 'Scans are still queued: $error');
      }
    } on StateError catch (error) {
      if (mounted) {
        setState(
          () => _syncMessage = 'Scans are still queued: ${error.message}',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSyncing = false);
      }
    }
  }

  Future<void> _loadRemoteScans() async {
    if (!mounted || _isLoadingLogs) {
      return;
    }
    setState(() {
      _isLoadingLogs = true;
      _logLoadError = null;
    });
    try {
      final scans = await fetchAnalysisLogs();
      if (mounted) {
        setState(() => _remoteScans = scans);
      }
    } on Exception catch (error) {
      if (mounted) {
        setState(() => _logLoadError = 'Could not load saved readings: $error');
      }
    } on StateError catch (error) {
      if (mounted) {
        setState(
          () =>
              _logLoadError = 'Could not load saved readings: ${error.message}',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingLogs = false);
      }
    }
  }

  List<SoilScan> get _visibleScans {
    final scans = <String, SoilScan>{
      for (final scan in _remoteScans) scan.id: scan,
      for (final scan in currentUserScans) scan.id: scan,
    }.values.toList();
    scans.sort((a, b) => b.scannedAt.compareTo(a.scannedAt));
    return scans;
  }

  Future<void> _logOut() async {
    await AuthService.signOut();
    if (!mounted) {
      return;
    }
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute<void>(builder: (context) => const LoginScreen()),
      (route) => false,
    );
  }

  void _startScan() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (context) => const ScanScreen()),
    ).then((_) {
      if (mounted) {
        setState(() {});
        _loadRemoteScans();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isOfficer =
        currentUser.role == 'agronomist' || currentUser.role == 'admin';
    final labels = isOfficer
        ? const ['Overview', 'Soil records', 'Crop guide']
        : const ['Home', 'My plots', 'Crop guide'];
    final icons = isOfficer
        ? const [Icons.insights_outlined, Icons.map_outlined, Icons.menu_book]
        : const [Icons.home_outlined, Icons.grid_view_rounded, Icons.menu_book];

    return Scaffold(
      backgroundColor: _canvas,
      appBar: AppBar(
        backgroundColor: _canvas,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 20,
        title: Row(
          children: [
            const Icon(Icons.eco_rounded, color: _forest, size: 25),
            const SizedBox(width: 8),
            Text(
              'SoilDex',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: _forest,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Log out',
            onPressed: _logOut,
            icon: const Icon(Icons.logout_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: IndexedStack(
              index: _selectedTab,
              children: [
                isOfficer ? _officerOverview() : _farmerHome(),
                _plotsPage(),
                _cropGuidePage(),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: (index) => setState(() => _selectedTab = index),
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFE2EEDC),
        destinations: [
          for (var index = 0; index < labels.length; index++)
            NavigationDestination(
              icon: Icon(icons[index]),
              label: labels[index],
            ),
        ],
      ),
    );
  }

  Widget _farmerHome() {
    final scans = _visibleScans;
    return ListView(
      key: const PageStorageKey<String>('farmer-home'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Text(
          'CABADBARAN CITY  ·  MAHABA',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: _leaf,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Good morning, ${currentUser.name.split(' ').first}',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(color: _ink, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 18),
        const _WeatherCard(),
        const SizedBox(height: 18),
        _ScanBanner(onPressed: _startScan),
        const SizedBox(height: 24),
        _SectionHeading(
          title: 'Your fields',
          action: TextButton(
            onPressed: () => setState(() => _selectedTab = 1),
            child: const Text('See all'),
          ),
        ),
        const SizedBox(height: 8),
        _FieldSummaryCard(
          title: 'Rice field',
          location: 'Mahaba · Updated today',
          crop: 'Paddy rice',
          icon: Icons.grass_rounded,
          color: const Color(0xFFE8F0E2),
          onTap: () => setState(() => _selectedTab = 1),
        ),
        const SizedBox(height: 10),
        _FieldSummaryCard(
          title: 'Cacao plot',
          location: 'Cabadbaran · Last checked 3 days ago',
          crop: 'Cacao',
          icon: Icons.forest_rounded,
          color: const Color(0xFFF4EBDC),
          onTap: () => setState(() => _selectedTab = 1),
        ),
        if (scans.isNotEmpty) ...[
          const SizedBox(height: 24),
          _SectionHeading(title: 'Recent soil reading'),
          const SizedBox(height: 8),
          _RecentScanCard(
            scan: scans.first,
            onTap: () => _openReport(scans.first),
          ),
        ],
        _syncStatus(),
      ],
    );
  }

  Widget _officerOverview() {
    final scans = _visibleScans;
    final averagePh = scans.isEmpty
        ? '—'
        : (scans.map((scan) => scan.ph).reduce((a, b) => a + b) / scans.length)
              .toStringAsFixed(1);
    return ListView(
      key: const PageStorageKey<String>('officer-overview'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Text(
          'AGRICULTURAL OFFICER',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: _leaf,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'City soil overview',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(color: _ink, fontWeight: FontWeight.w800),
        ),
        const Text('Cabadbaran City · Saved soil records'),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: _OfficerStat(
                value: '${scans.length}',
                label: 'Soil records',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _OfficerStat(value: averagePh, label: 'Average pH'),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: _OfficerStat(value: '2', label: 'Crops tracked'),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _forest,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.map_outlined, color: Colors.white, size: 28),
              const SizedBox(height: 18),
              Text(
                'Soil health map',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Explore submitted soil readings by area. Map layers are a preview and need verified field data.',
                style: TextStyle(color: Color(0xFFDCE8D9), height: 1.4),
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () => setState(() => _selectedTab = 1),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white70),
                ),
                icon: const Icon(Icons.pin_drop_outlined),
                label: const Text('View soil records'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        _SectionHeading(title: 'Community insights'),
        const SizedBox(height: 8),
        const _InsightCard(
          icon: Icons.water_drop_outlined,
          title: 'Keep checking soil moisture',
          subtitle: 'Recent readings can help identify fields that may need a closer look.',
        ),
        const SizedBox(height: 10),
        const _InsightCard(
          icon: Icons.info_outline,
          title: 'Readings are provisional',
          subtitle: 'Confirm recommendations with local soil testing and an extension worker.',
        ),
        if (scans.isNotEmpty) ...[
          const SizedBox(height: 22),
          _SectionHeading(title: 'Latest records'),
          const SizedBox(height: 8),
          for (final scan in scans.take(3)) ...[
            _RecentScanCard(scan: scan, onTap: () => _openReport(scan)),
            const SizedBox(height: 8),
          ],
        ],
        _syncStatus(),
      ],
    );
  }

  Widget _plotsPage() {
    final scans = _visibleScans;
    final fields =
        <({String title, String location, String crop, IconData icon})>[
          (
            title: 'Rice field',
            location: 'Mahaba · Cabadbaran',
            crop: 'Paddy rice',
            icon: Icons.grass_rounded,
          ),
          (
            title: 'Cacao plot',
            location: 'Cabadbaran City',
            crop: 'Cacao',
            icon: Icons.forest_rounded,
          ),
        ].where((field) {
          final query = _plotSearch.toLowerCase();
          return field.title.toLowerCase().contains(query) ||
              field.location.toLowerCase().contains(query) ||
              field.crop.toLowerCase().contains(query);
        }).toList();

    return ListView(
      key: const PageStorageKey<String>('plots'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Text(
          'MY PLOTS',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: _leaf,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Your fields',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(color: _ink, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _plotSearch = value.trim()),
          decoration: InputDecoration(
            hintText: 'Search plots or crops',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _plotSearch.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _plotSearch = '');
                    },
                    icon: const Icon(Icons.close),
                  ),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (fields.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: Text('No plots match that search.')),
          )
        else
          for (final field in fields) ...[
            _FieldSummaryCard(
              title: field.title,
              location: field.location,
              crop: field.crop,
              icon: field.icon,
              color: field.crop == 'Cacao'
                  ? const Color(0xFFF4EBDC)
                  : const Color(0xFFE8F0E2),
              onTap: () => _showPlotDetails(field.title, field.crop),
            ),
            const SizedBox(height: 12),
          ],
        const SizedBox(height: 6),
        Text(
          'Soil records',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: _ink, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (scans.isEmpty)
          const Text('Your saved soil readings will appear here.')
        else
          for (final scan in scans)
            _RecentScanCard(scan: scan, onTap: () => _openReport(scan)),
      ],
    );
  }

  Widget _cropGuidePage() {
    return ListView(
      key: const PageStorageKey<String>('crop-guide'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Text(
          'GROWING GUIDE',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: _leaf,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Crop guide',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(color: _ink, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'Quick reference ranges. Local varieties and conditions vary.',
        ),
        const SizedBox(height: 18),
        const _CropGuideCard(
          crop: 'Paddy rice',
          detail: 'Often grows well in slightly acidic soil.',
          range: 'pH 5.5–6.5  ·  Moisture 40–80%',
          icon: Icons.grass_rounded,
          color: Color(0xFFE8F0E2),
        ),
        const SizedBox(height: 12),
        const _CropGuideCard(
          crop: 'Cacao',
          detail: 'Prefers steady moisture and well-drained soil.',
          range: 'pH 6.0–7.0  ·  Moisture 25–55%',
          icon: Icons.forest_rounded,
          color: Color(0xFFF4EBDC),
        ),
        const SizedBox(height: 12),
        const _CropGuideCard(
          crop: 'Banana',
          detail: 'Needs consistent moisture and good drainage.',
          range: 'pH 5.5–7.0  ·  Moisture 30–60%',
          icon: Icons.spa_outlined,
          color: Color(0xFFF4F0D8),
        ),
        const SizedBox(height: 18),
        const _InsightCard(
          icon: Icons.info_outline,
          title: 'Use this as a guide',
          subtitle: 'These are broad reference ranges, not a fertilizer prescription. Ask your local agricultural office before applying amendments.',
        ),
      ],
    );
  }

  Widget _syncStatus() {
    final pendingScans = LocalScanStore.instance.pendingScans;
    if (pendingScans.isEmpty &&
        _syncMessage == null &&
        _logLoadError == null &&
        !_isLoadingLogs) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Card(
        color: Colors.white,
        child: ListTile(
          leading: _isSyncing
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.cloud_sync_outlined, color: _forest),
          title: Text(
            _syncMessage ??
                _logLoadError ??
                (pendingScans.isNotEmpty
                    ? '${pendingScans.length} scan(s) waiting to sync'
                    : 'Loading saved soil readings...'),
          ),
          subtitle: pendingScans.isNotEmpty
              ? const Text('Saved on this device')
              : null,
          trailing: IconButton(
            tooltip: pendingScans.isNotEmpty
                ? 'Sync pending scans'
                : 'Reload soil readings',
            onPressed: pendingScans.isNotEmpty
                ? (_isSyncing ? null : _syncPendingScans)
                : (_isLoadingLogs ? null : _loadRemoteScans),
            icon: Icon(pendingScans.isNotEmpty ? Icons.sync : Icons.refresh),
          ),
        ),
      ),
    );
  }

  void _openReport(SoilScan scan) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (context) => ReportScreen(scan: scan)),
    );
  }

  void _showPlotDetails(String title, String crop) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: _canvas,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text('$crop · Cabadbaran City'),
              const SizedBox(height: 14),
              const Text(
                'Plot details are sample content in this prototype. Run a soil reading to start tracking this field.',
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  _startScan();
                },
                icon: const Icon(Icons.sensors_outlined),
                label: const Text('Check soil'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WeatherCard extends StatelessWidget {
  const _WeatherCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF1E3),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.wb_sunny_rounded,
            color: Color(0xFFD99436),
            size: 38,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '29°  Mostly sunny',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: _ink, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                const Text('Mahaba today · Check soil before watering'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanBanner extends StatelessWidget {
  const _ScanBanner({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: _forest,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.sensors_rounded, color: Color(0xFFD8E9C9), size: 28),
          const SizedBox(height: 14),
          Text(
            'Know your soil.\nGrow with confidence.',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              height: 1.15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Check your field readings and get simple next steps.',
            style: TextStyle(color: Color(0xFFE0EBDD), height: 1.4),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE9F1DF),
              foregroundColor: _forest,
            ),
            icon: const Icon(Icons.arrow_forward_rounded),
            label: const Text('Scan my soil'),
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: _ink, fontWeight: FontWeight.w800),
        ),
        ?action,
      ],
    );
  }
}

class _FieldSummaryCard extends StatelessWidget {
  const _FieldSummaryCard({
    required this.title,
    required this.location,
    required this.crop,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String location;
  final String crop;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: color,
          foregroundColor: _forest,
          child: Icon(icon),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('$crop  ·  $location'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}

class _RecentScanCard extends StatelessWidget {
  const _RecentScanCard({required this.scan, required this.onTap});

  final SoilScan scan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFFE8F0E2),
          foregroundColor: _forest,
          child: const Icon(Icons.science_outlined),
        ),
        title: Text('${scan.cropName} soil check'),
        subtitle: Text(
          'pH ${scan.ph}  ·  Grade ${scan.cropRelativeGrade}  ·  '
          '${formatScanDate(scan.scannedAt)}',
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}

class _OfficerStat extends StatelessWidget {
  const _OfficerStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(color: _forest, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      child: ListTile(
        contentPadding: const EdgeInsets.all(14),
        leading: Icon(icon, color: _leaf),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(subtitle),
        ),
      ),
    );
  }
}

class _CropGuideCard extends StatelessWidget {
  const _CropGuideCard({
    required this.crop,
    required this.detail,
    required this.range,
    required this.icon,
    required this.color,
  });

  final String crop;
  final String detail;
  final String range;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: color,
              foregroundColor: _forest,
              child: Icon(icon),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    crop,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(detail),
                  const SizedBox(height: 8),
                  Text(
                    range,
                    style: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(color: _forest, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
