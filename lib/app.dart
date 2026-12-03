import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/app_info.dart';
import 'core/theme.dart';
import 'screens/home_shell.dart';

class LinkScannerApp extends StatelessWidget {
  const LinkScannerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: UiThemeController.instance,
      builder: (context, _) {
        final isDark = UiThemeController.instance.isDark;
        return MaterialApp(
          title: kAppName,
          debugShowCheckedModeBanner: false,
          theme: buildLightTheme(),
          darkTheme: buildTheme(),
          themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const HomeShell(),
        );
      },
    );
  }
}
