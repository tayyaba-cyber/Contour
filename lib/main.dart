import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'config.dart';
import 'firebase_options.dart';
import 'models/store.dart';
import 'services/notify.dart';
import 'services/remote.dart';
import 'services/sheet_logger.dart';
import 'screens/auth.dart';
import 'screens/dietician.dart';
import 'screens/today.dart';
import 'screens/extras.dart';
import 'screens/progress.dart';
import 'screens/settings.dart';

final store = Store();
bool firebaseReady = false;

// Theme colours. Defaults = your original pastel palette. Accent presets change pink/violet at runtime.
Color pink = const Color(0xFFE85D9E);
Color violet = const Color(0xFFA879F5);
Color blush = const Color(0xFFFFF5FA);
Color ink = const Color(0xFF49334F);
const lavender = Color(0xFFC7A6F7);
const berry = Color(0xFFE85D9E);

class AccentPreset {
  final String id, name;
  final Color primary, secondary;
  const AccentPreset(this.id, this.name, this.primary, this.secondary);
}

const accentPresets = [
  AccentPreset('pink', 'Default Pastel Pink', Color(0xFFE85D9E), Color(0xFFA879F5)),
  AccentPreset('lavender', 'Lavender Mist', Color(0xFF9B7FE6), Color(0xFFE88BC0)),
  AccentPreset('mint', 'Mint Sage', Color(0xFF55B592), Color(0xFF8FA8E8)),
  AccentPreset('peach', 'Peach Cream', Color(0xFFF08F6A), Color(0xFFE585A8)),
];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await store.init();
  try {
    await Notify.init();
  } catch (_) {}
  final opts = DefaultFirebaseOptions.currentPlatform;
  if (opts.apiKey != 'REPLACE_ME') {
    try {
      await Firebase.initializeApp(options: opts);
      firebaseReady = true;
      try {
        await FirebaseAppCheck.instance.activate(androidProvider: (kDebugMode || kAppCheckDebug) ? AndroidProvider.debug : AndroidProvider.playIntegrity);
      } catch (_) {}
      try {
        FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true);
      } catch (_) {}
      await Remote.init().timeout(const Duration(seconds: 6), onTimeout: () {});
      unawaited(SheetLogger.flush());
    } catch (_) {}
  }
  store.addListener(() => Notify.reschedule(store));
  runApp(const ContourApp());
}

ThemeData buildTheme(bool dark) {
  final surface = dark ? const Color(0xFF2B2231) : Colors.white;
  final field = dark ? const Color(0xFF352B3D) : const Color(0xFFFFF8FC);
  final line = dark ? const Color(0xFF45394E) : const Color(0xFFF4DFEC);
  final text = dark ? const Color(0xFFF4E9F7) : ink;
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: pink, brightness: dark ? Brightness.dark : Brightness.light, primary: pink, secondary: violet, surface: surface),
    scaffoldBackgroundColor: dark ? const Color(0xFF1C1721) : blush,
    textTheme: GoogleFonts.poppinsTextTheme().apply(bodyColor: text, displayColor: text),
    appBarTheme: AppBarTheme(backgroundColor: dark ? const Color(0xFF1C1721) : blush, foregroundColor: text, elevation: 0, centerTitle: false),
    cardTheme: CardThemeData(color: surface.withOpacity(.92), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: field, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), border: OutlineInputBorder(borderRadius: BorderRadius.circular(17), borderSide: BorderSide.none), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(17), borderSide: BorderSide(color: line)), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(17), borderSide: BorderSide(color: pink, width: 1.4))),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: surface.withOpacity(.96), indicatorColor: pink.withOpacity(dark ? .28 : .2), labelTextStyle: WidgetStateProperty.all(const TextStyle(fontWeight: FontWeight.w600, fontSize: 11))),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: pink, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13))),
  );
}

class ContourApp extends StatelessWidget {
  const ContourApp({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (_, __) {
          final dark = store.s['theme'] == 'dark';
          final a = accentPresets.firstWhere((e) => e.id == store.s['accent'], orElse: () => accentPresets.first);
          pink = a.primary;
          violet = a.secondary;
          blush = const Color(0xFFFFF5FA);
          ink = dark ? const Color(0xFFF4E9F7) : const Color(0xFF49334F);
          return MaterialApp(
            title: 'Contour',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(dark),
            home: const AuthGate(),
          );
        },
      );
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context) {
    if (!firebaseReady) return const _SetupNeeded();
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const _Splash();
        final u = snap.data;
        if (u == null) {
          if (store.uid != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              store.detach();
              Notify.cancelAll();
            });
          }
          return const AuthScreen();
        }
        return _Boot(key: ValueKey(u.uid), user: u);
      },
    );
  }
}

class _Boot extends StatefulWidget {
  final User user;
  const _Boot({super.key, required this.user});
  @override
  State<_Boot> createState() => _BootState();
}

class _BootState extends State<_Boot> {
  bool ready = false;
  @override
  void initState() {
    super.initState();
    store.attach(widget.user.uid, name: pendingName ?? widget.user.displayName, email: widget.user.email).whenComplete(() {
      pendingName = null;
      SheetLogger.flush();
      if (mounted) setState(() => ready = true);
    });
  }

  @override
  Widget build(BuildContext context) => ready ? const Shell() : const _Splash();
}

class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) => Scaffold(body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text('Contour', style: GoogleFonts.dancingScript(fontSize: 46, fontWeight: FontWeight.w700, color: const Color(0xFF743A79))), const SizedBox(height: 14), CircularProgressIndicator(color: pink)])));
}

class _SetupNeeded extends StatelessWidget {
  const _SetupNeeded();
  @override
  Widget build(BuildContext context) => Scaffold(body: SafeArea(child: Padding(padding: const EdgeInsets.all(28), child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.cloud_off_rounded, size: 54, color: pink), const SizedBox(height: 14), const Text('Firebase is not set up yet', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)), const SizedBox(height: 8), const Text('Open lib/firebase_options.dart and paste your Firebase values (see SETUP_GUIDE.md, Step 3), then rebuild the app.', textAlign: TextAlign.center)])))));
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int i = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateCheck());
  }

  void _updateCheck() {
    if (!mounted || !Remote.updateAvailable) return;
    showDialog(
      context: context,
      barrierDismissible: !Remote.force,
      builder: (_) => PopScope(
        canPop: !Remote.force,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
          title: const Text('Update available ✨'),
          content: Text('Contour ${Remote.latest} is ready (you have $kAppVersion).${Remote.force ? ' This update is required to continue.' : ''}'),
          actions: [
            if (!Remote.force) TextButton(onPressed: () => Navigator.pop(context), child: const Text('Later')),
            FilledButton(
              onPressed: () {
                if (Remote.url.isNotEmpty) launchUrl(Uri.parse(Remote.url), mode: LaunchMode.externalApplication);
              },
              child: const Text('Download'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: RichText(text: TextSpan(children: [
            TextSpan(text: 'Contour ', style: GoogleFonts.dancingScript(fontSize: 31, fontWeight: FontWeight.w700, color: isDarkTheme(context) ? const Color(0xFFE9B8F0) : const Color(0xFF743A79))),
            TextSpan(text: '♡', style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: ink)),
          ])),
          actions: [IconButton(tooltip: 'AI Dietician', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DieticianScreen())), icon: Icon(Icons.auto_awesome, color: violet.withOpacity(.9))), const SizedBox(width: 8)],
        ),
        body: SafeArea(child: IndexedStack(index: i, children: const [TodayScreen(), ExtrasScreen(), ProgressScreen(), SettingsScreen()])),
        bottomNavigationBar: NavigationBar(height: 69, selectedIndex: i, onDestinationSelected: (v) => setState(() => i = v), destinations: [
          NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded, color: pink), label: 'Home'),
          NavigationDestination(icon: const Icon(Icons.icecream_outlined), selectedIcon: Icon(Icons.icecream, color: pink), label: 'Extras'),
          NavigationDestination(icon: const Icon(Icons.auto_graph_outlined), selectedIcon: Icon(Icons.auto_graph, color: pink), label: 'Progress'),
          NavigationDestination(icon: const Icon(Icons.tune_rounded), selectedIcon: Icon(Icons.tune_rounded, color: pink), label: 'Settings'),
        ]),
      );
}

bool isDarkTheme(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
