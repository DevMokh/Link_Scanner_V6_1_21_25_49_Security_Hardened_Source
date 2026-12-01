// Generated from the Firebase Android app registered as com.company.linkscannerv8.
// Firebase client configuration is public app configuration; Firestore Security Rules
// are the authorization boundary. Do not put service-account credentials in this app.
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (defaultTargetPlatform == TargetPlatform.android) return android;
    throw UnsupportedError(
      'Link Scanner V8 Firebase options are configured for Android only.',
    );
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: "AIzaSyCfCZhFUwLPvz64PBlpsSpN-L-Fr8IBpis",
    appId: "1:509716629033:android:ce536548a451c2f2d03e38",
    messagingSenderId: "509716629033",
    projectId: "link-scanner-5f9a5",
    storageBucket: "link-scanner-5f9a5.firebasestorage.app",
  );
}
