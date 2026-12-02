import 'package:flutter/material.dart';

import 'services/auth_service.dart';
import 'services/local_scan_store.dart';
import 'screens/dashboard_screen.dart';
import 'screens/login_screen.dart';

/// Starts SoilDex.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalScanStore.initialize();
  await AuthService.initialize();
  runApp(const SoilDexApp());
}

/// The root widget. It paints the app with a green Material 3 theme
/// and shows [LoginScreen] first.
class SoilDexApp extends StatelessWidget {
  const SoilDexApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SoilDex',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1E5631),
          surface: const Color(0xFFF5F6F1),
        ),
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
          filled: true,
          fillColor: Colors.white,
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE7EAE3)),
          ),
        ),
        appBarTheme: const AppBarTheme(centerTitle: false, elevation: 0),
      ),
      home: AuthService.accessToken == null
          ? const LoginScreen()
          : const DashboardScreen(),
    );
  }
}
