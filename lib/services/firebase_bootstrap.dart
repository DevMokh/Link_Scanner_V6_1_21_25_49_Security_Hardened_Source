import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';

/// Best-effort Firebase startup. A Firebase outage or missing Android
/// configuration must not prevent local scanning or opening the application.
class FirebaseBootstrap {
  FirebaseBootstrap._();

  static bool _ready = false;
  static bool get isReady => _ready;

  static Future<void> initialize() async {
    if (!Platform.isAndroid) return;

    try {
      if (Firebase.apps.isNotEmpty) {
        _ready = true;
        return;
      }
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      _ready = true;
    } catch (error) {
      _ready = false;
      debugPrint('Firebase initialization unavailable: ${error.runtimeType}');
    }
  }
}
