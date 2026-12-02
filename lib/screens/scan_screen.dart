import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter/material.dart';

import '../models/mock_data.dart';
import '../services/analysis_api.dart';
import '../services/local_scan_store.dart';
import 'report_screen.dart';

/// Manual-entry form for testing the diagnostic flow without probe hardware.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _phController = TextEditingController();
  final TextEditingController _ecController = TextEditingController();
  final TextEditingController _moistureController = TextEditingController();
  final TextEditingController _temperatureController = TextEditingController();

  // Null until the user picks a crop from the dropdown.
  String? _crop;

  bool _isSubmitting = false;
  bool _isBleEnabled = false;
  bool _isBleScanning = false;
  bool _isBleConnecting = false;
  BluetoothAdapterState _adapterState = BluetoothAdapterState.unknown;
  BluetoothDevice? _connectedProbe;
  List<ScanResult> _nearbyProbes = const [];
  String? _bleMessage;
  StreamSubscription<BluetoothAdapterState>? _adapterSubscription;
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  Timer? _scanTimer;

  @override
  void dispose() {
    _adapterSubscription?.cancel();
    _scanSubscription?.cancel();
    _scanTimer?.cancel();
    if (_isBleScanning) {
      FlutterBluePlus.stopScan();
    }
    final connectedProbe = _connectedProbe;
    if (connectedProbe != null) {
      connectedProbe.disconnect();
    }
    _phController.dispose();
    _ecController.dispose();
    _moistureController.dispose();
    _temperatureController.dispose();
    super.dispose();
  }

  Future<void> _toggleBle(bool enabled) async {
    if (!enabled) {
      _adapterSubscription?.cancel();
      _adapterSubscription = null;
      _scanTimer?.cancel();
      await _scanSubscription?.cancel();
      _scanSubscription = null;
      try {
        await FlutterBluePlus.stopScan();
        await _connectedProbe?.disconnect();
      } on FlutterBluePlusException catch (error) {
        if (mounted) {
          setState(() => _bleMessage = 'Could not close the probe: $error');
        }
      } on PlatformException catch (error) {
        if (mounted) {
          setState(
            () => _bleMessage = 'Could not close the probe: ${error.message}',
          );
        }
      }
      if (mounted) {
        setState(() {
          _isBleEnabled = false;
          _isBleScanning = false;
          _connectedProbe = null;
          _nearbyProbes = const [];
        });
      }
      return;
    }

    try {
      final state = await FlutterBluePlus.adapterState.first.timeout(
        const Duration(seconds: 5),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _adapterState = state;
        _isBleEnabled = state == BluetoothAdapterState.on;
        _bleMessage = state == BluetoothAdapterState.on
            ? 'Bluetooth is on. You can search for a test probe.'
            : _bluetoothHelp(state);
      });
      if (state == BluetoothAdapterState.on) {
        _adapterSubscription ??= FlutterBluePlus.adapterState.listen(
          _onAdapterStateChanged,
          onError: (Object error) {
            if (mounted) {
              setState(
                () => _bleMessage = 'Bluetooth status unavailable: $error',
              );
            }
          },
        );
      }
    } on TimeoutException {
      if (mounted) {
        setState(() {
          _isBleEnabled = false;
          _bleMessage =
              'Could not check Bluetooth. Manual entry is still ready.';
        });
      }
    } on FlutterBluePlusException catch (error) {
      if (mounted) {
        setState(() {
          _isBleEnabled = false;
          _bleMessage =
              'Bluetooth is unavailable: ${error.description ?? error}';
        });
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          _isBleEnabled = false;
          _bleMessage =
              'Bluetooth is unavailable: ${error.message ?? 'check device settings'}';
        });
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() {
          _isBleEnabled = false;
          _bleMessage = 'BLE testing is not available on this platform. Manual entry is ready.';
        });
      }
    }
  }

  void _onAdapterStateChanged(BluetoothAdapterState state) {
    if (!mounted) {
      return;
    }
    setState(() {
      _adapterState = state;
      if (state != BluetoothAdapterState.on) {
        _isBleEnabled = false;
        _isBleScanning = false;
        _nearbyProbes = const [];
        _bleMessage = _bluetoothHelp(state);
      }
    });
    if (state != BluetoothAdapterState.on) {
      _scanTimer?.cancel();
      FlutterBluePlus.stopScan();
    }
  }

  Future<void> _scanForProbes() async {
    if (!_isBleEnabled || _isBleScanning) {
      return;
    }
    setState(() {
      _isBleScanning = true;
      _nearbyProbes = const [];
      _bleMessage = 'Searching nearby for Bluetooth devices...';
    });
    try {
      await _scanSubscription?.cancel();
      _scanSubscription = FlutterBluePlus.scanResults.listen(
        (results) {
          if (mounted) {
            setState(() => _nearbyProbes = results);
          }
        },
        onError: (Object error) {
          if (mounted) {
            setState(() {
              _isBleScanning = false;
              _bleMessage = 'Could not search for probes: $error';
            });
          }
        },
      );
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 10));
      _scanTimer?.cancel();
      _scanTimer = Timer(const Duration(seconds: 10), () {
        if (mounted) {
          setState(() {
            _isBleScanning = false;
            _bleMessage = _nearbyProbes.isEmpty
                ? 'No Bluetooth devices found. You can still enter readings manually.'
                : 'Select a nearby device to connect.';
          });
        }
      });
    } on FlutterBluePlusException catch (error) {
      if (mounted) {
        setState(() {
          _isBleScanning = false;
          _bleMessage =
              'Could not search for probes: ${error.description ?? error}';
        });
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          _isBleScanning = false;
          _bleMessage = 'Could not search for probes: ${error.message}';
        });
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() {
          _isBleScanning = false;
          _bleMessage = 'BLE scanning is unavailable on this platform. Manual entry is ready.';
        });
      }
    }
  }

  Future<void> _connectToProbe(BluetoothDevice device) async {
    setState(() {
      _isBleConnecting = true;
      _bleMessage = 'Connecting to ${_deviceName(device)}...';
    });
    _scanTimer?.cancel();
    try {
      await FlutterBluePlus.stopScan();
      await device.connect(
        license: License.nonprofit,
        timeout: const Duration(seconds: 15),
      );
      final services = await device.discoverServices();
      if (!mounted) {
        return;
      }
      setState(() {
        _connectedProbe = device;
        _isBleScanning = false;
        _isBleConnecting = false;
        _bleMessage =
            'Connected. Sensor data format is not configured yet; '
            'enter readings below.';
        _nearbyProbes = const [];
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Probe connected (${services.length} services found). Enter values manually for testing.',
          ),
        ),
      );
    } on FlutterBluePlusException catch (error) {
      if (mounted) {
        setState(() {
          _isBleConnecting = false;
          _bleMessage =
              'Could not connect to probe: ${error.description ?? error}';
        });
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          _isBleConnecting = false;
          _bleMessage = 'Could not connect to probe: ${error.message}';
        });
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() {
          _isBleConnecting = false;
          _bleMessage = 'BLE connections are unavailable on this platform. Manual entry is ready.';
        });
      }
    } on TimeoutException {
      if (mounted) {
        setState(() {
          _isBleConnecting = false;
          _bleMessage =
              'The probe did not connect in time. Try again or enter manually.';
        });
      }
    }
  }

  String _bluetoothHelp(BluetoothAdapterState state) {
    switch (state) {
      case BluetoothAdapterState.on:
        return 'Bluetooth is on. You can search for a test probe.';
      case BluetoothAdapterState.off:
        return 'Turn Bluetooth on in your device settings to use a probe.';
      case BluetoothAdapterState.unauthorized:
        return 'Allow Bluetooth access in your device settings.';
      case BluetoothAdapterState.unavailable:
        return 'This device does not support Bluetooth. Enter readings manually.';
      case BluetoothAdapterState.turningOn:
      case BluetoothAdapterState.turningOff:
      case BluetoothAdapterState.unknown:
        return 'Bluetooth is not ready yet. Manual entry is still available.';
    }
  }

  String _deviceName(BluetoothDevice device) {
    final name = device.platformName.isNotEmpty
        ? device.platformName
        : device.advName;
    return name.isNotEmpty ? name : device.remoteId.str;
  }

  Future<void> _runScan() async {
    if (_isSubmitting) {
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final crop = _crop;
    if (crop == null) {
      return;
    }

    final ph = double.parse(_phController.text.trim());
    final ec = double.parse(_ecController.text.trim());
    final moisture = double.parse(_moistureController.text.trim());
    final temperature = double.parse(_temperatureController.text.trim());

    setState(() => _isSubmitting = true);
    try {
      final scan = diagnoseScan(
        cropName: crop,
        ph: ph,
        ec: ec,
        moisture: moisture,
        temperature: temperature,
        photoCaptured: false,
      );

      await LocalScanStore.instance.save(scan);
      String? syncError;
      try {
        await syncPendingScans();
      } on Exception catch (error) {
        syncError = error.toString();
      } on StateError catch (error) {
        syncError = error.message;
      }

      if (!mounted) {
        return;
      }
      if (syncError != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved offline; sync will retry: $syncError')),
        );
      }
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute<void>(builder: (context) => ReportScreen(scan: scan)),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save this scan locally: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F1),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F6F1),
        surfaceTintColor: Colors.transparent,
        title: const Text('Check your soil'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'A few readings can help you understand what your field needs.',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: const Color(0xFF23332A),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Enter your probe readings below. Connect a compatible soil probe to use automatic readings in a future version.',
                    style: TextStyle(height: 1.4),
                  ),
                  const SizedBox(height: 18),
                  Card(
                    color: const Color(0xFFEAF1E3),
                    child: const Padding(
                      padding: EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline, color: Color(0xFF1E5631)),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'These results use broad provisional ranges and are not a substitute for a local soil test.',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _bleTestingCard(),
                  const SizedBox(height: 20),
                  Text(
                    'Field details',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _crop,
                    decoration: const InputDecoration(
                      labelText: 'What are you growing?',
                      prefixIcon: Icon(Icons.grass_outlined),
                    ),
                    items: [
                      for (final crop in targetCrops)
                        DropdownMenuItem<String>(
                          value: crop,
                          child: Text(crop),
                        ),
                    ],
                    onChanged: (value) {
                      setState(() => _crop = value);
                    },
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Choose a target crop.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _phController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Soil pH',
                      prefixIcon: Icon(Icons.science_outlined),
                    ),
                    validator: (value) => _numberInRange(
                      value,
                      label: 'Soil pH',
                      min: 0,
                      max: 14,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _ecController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Salts (EC, dS/m)',
                      prefixIcon: Icon(Icons.bolt_outlined),
                    ),
                    validator: (value) =>
                        _numberInRange(value, label: 'EC', min: 0, max: 20),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _moistureController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Moisture (%)',
                      prefixIcon: Icon(Icons.water_drop_outlined),
                    ),
                    validator: (value) => _numberInRange(
                      value,
                      label: 'Moisture',
                      min: 0,
                      max: 100,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _temperatureController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Temperature (°C)',
                      prefixIcon: Icon(Icons.thermostat_outlined),
                    ),
                    validator: (value) => _numberInRange(
                      value,
                      label: 'Temperature',
                      min: -10,
                      max: 60,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _isSubmitting ? null : _runScan,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF1E5631),
                      minimumSize: const Size.fromHeight(52),
                    ),
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.arrow_forward_rounded),
                    label: Text(
                      _isSubmitting
                          ? 'Preparing your results...'
                          : 'See my results',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bleTestingCard() {
    final bluetoothIsOn = _adapterState == BluetoothAdapterState.on;
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'BLE probe (testing)',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                _connectedProbe == null
                    ? 'Optional · requires Bluetooth to be on'
                    : 'Connected to ${_deviceName(_connectedProbe!)}',
              ),
              value: _isBleEnabled,
              onChanged: _isBleConnecting ? null : _toggleBle,
            ),
            const Text(
              'Manual readings remain available with Bluetooth off or no probe.',
              style: TextStyle(color: Color(0xFF59665D)),
            ),
            if (_bleMessage != null) ...[
              const SizedBox(height: 10),
              Text(
                _bleMessage!,
                style: TextStyle(
                  color: bluetoothIsOn
                      ? const Color(0xFF1E5631)
                      : const Color(0xFF59665D),
                ),
              ),
            ],
            if (_isBleEnabled && _connectedProbe == null) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _isBleScanning || _isBleConnecting
                    ? null
                    : _scanForProbes,
                icon: _isBleScanning || _isBleConnecting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.bluetooth_searching),
                label: Text(
                  _isBleScanning
                      ? 'Searching...'
                      : _isBleConnecting
                      ? 'Connecting...'
                      : 'Find nearby devices',
                ),
              ),
              for (final result in _nearbyProbes)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.bluetooth,
                    color: Color(0xFF1E5631),
                  ),
                  title: Text(_deviceName(result.device)),
                  subtitle: Text(
                    '${result.device.remoteId.str} · ${result.rssi} dBm',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _isBleConnecting
                      ? null
                      : () => _connectToProbe(result.device),
                ),
            ],
            if (_connectedProbe != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => _toggleBle(false),
                  icon: const Icon(Icons.link_off),
                  label: const Text('Disconnect probe'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Checks that [value] is a number inside [min] and [max].
String? _numberInRange(
  String? value, {
  required String label,
  required double min,
  required double max,
}) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) {
    return 'Enter $label.';
  }
  final parsed = double.tryParse(text);
  if (parsed == null) {
    return '$label must be a number.';
  }
  if (parsed < min || parsed > max) {
    return '$label must be between $min and $max.';
  }
  return null;
}
