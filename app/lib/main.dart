import 'package:flutter/material.dart';

import 'appearance.dart';
import 'screens/splash_screen.dart';
import 'session.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Session.load();
  await AppearanceSetting.load();
  runApp(const PuzzledApp());
}

class PuzzledApp extends StatelessWidget {
  const PuzzledApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppearanceSetting.mode,
      builder: (context, mode, _) => MaterialApp(
        title: 'Puzzled',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: mode,
        // Large text is respected, up to the point where the game board would no longer fit.
        builder: (context, child) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.35, child: child!),
        home: const SplashScreen(),
      ),
    );
  }
}
