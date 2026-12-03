import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'core/theme.dart';
import 'services/firebase_bootstrap.dart';
import 'services/history_store.dart';
import 'services/legacy_data_cleanup.dart';
import 'services/progress_store.dart';
import 'services/settings_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Restore the saved appearance before the first frame.
  await UiThemeController.instance.load();
  final isDark = UiThemeController.instance.isDark;
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: C.surface,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
    ),
  );

  // Existing local stores and Firebase bootstrap remain unchanged.
  await Future.wait<void>(<Future<void>>[
    HistoryStore.instance.load(),
    SettingsStore.instance.load(),
    ProgressStore.instance.load(),
    FirebaseBootstrap.initialize(),
  ]);
  runApp(const LinkScannerApp());

  // Remove legacy cached files after the first frame without blocking startup.
  unawaited(
    LegacyDataCleanup.removeOpenPhishCache(
      supportDirectoryProvider: getApplicationSupportDirectory,
      temporaryDirectory: Directory.systemTemp,
    ),
  );
}
