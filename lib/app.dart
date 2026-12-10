import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';

class OutlyApp extends StatelessWidget {
  const OutlyApp({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeSettings>(
    valueListenable: themeController,
    builder: (context, settings, _) => MaterialApp(
      title: 'Outly',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light, accent: settings.accent),
      darkTheme: buildTheme(
        Brightness.dark,
        accent: settings.accent,
        pureBlack: settings.pureBlack,
      ),
      themeMode: settings.mode,
      home: const HomeScreen(),
    ),
  );
}
