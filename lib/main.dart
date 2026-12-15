import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'data/app_state.dart';
import 'ui/goals_page.dart';
import 'ui/home_page.dart';
import 'ui/movements_page.dart';
import 'ui/reports_page.dart';
import 'ui/simulator_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es_CO');
  final state = AppState();
  await state.init();
  runApp(ChangeNotifierProvider.value(value: state, child: const FinanzasApp()));
}

// Estos colores deben coincidir con los de .github/workflows/deploy.yml (franja de la barra de estado).
const _bg = Color(0xFF120B1F);
const _navBg = Color(0xFF1A1029);

class FinanzasApp extends StatelessWidget {
  const FinanzasApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF7C3AED),
      brightness: Brightness.dark,
    ).copyWith(surface: _bg);
    final theme = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: _bg,
      appBarTheme: const AppBarTheme(
          backgroundColor: _bg, surfaceTintColor: Colors.transparent, scrolledUnderElevation: 0),
      navigationBarTheme: NavigationBarThemeData(
          backgroundColor: _navBg, indicatorColor: scheme.primaryContainer),
    );
    return MaterialApp(
      title: 'Finanzas',
      debugShowCheckedModeBanner: false,
      locale: const Locale('es', 'CO'),
      supportedLocales: const [Locale('es', 'CO'), Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: theme,
      darkTheme: theme,
      themeMode: ThemeMode.dark,
      builder: (context, child) {
        // En iPhone (PWA) la app se dibuja bajo la barra de la hora: reservamos ese espacio.
        final mq = MediaQuery.of(context);
        if (kIsWeb && defaultTargetPlatform == TargetPlatform.iOS && mq.padding.top < 1) {
          return MediaQuery(
            data: mq.copyWith(
              padding: mq.padding.copyWith(top: 54),
              viewPadding: mq.viewPadding.copyWith(top: 54),
            ),
            child: child!,
          );
        }
        return child!;
      },
      home: const Shell(),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _i = 0;
  static const _pages = <Widget>[
    HomePage(),
    MovementsPage(),
    GoalsPage(),
    SimulatorPage(),
    ReportsPage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _i, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        onDestinationSelected: (v) => setState(() => _i = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Inicio'),
          NavigationDestination(icon: Icon(Icons.swap_vert), label: 'Movimientos'),
          NavigationDestination(icon: Icon(Icons.savings_outlined), selectedIcon: Icon(Icons.savings), label: 'Metas'),
          NavigationDestination(icon: Icon(Icons.calculate_outlined), selectedIcon: Icon(Icons.calculate), label: 'Simulador'),
          NavigationDestination(icon: Icon(Icons.insert_chart_outlined), selectedIcon: Icon(Icons.insert_chart), label: 'Reportes'),
        ],
      ),
    );
  }
}
