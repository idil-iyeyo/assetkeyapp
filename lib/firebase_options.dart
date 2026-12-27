// File generated from Firebase project `assetkeyapp` SDK configurations
// (Web via `firebase apps:sdkconfig WEB`, Android via `google-services.json`,
// iOS via `GoogleService-Info.plist`).
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for macos - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      case TargetPlatform.windows:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for windows - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBYJplTibUkmUCCmfNSwXJxiFC3lT1kVvQ',
    appId: '1:533556977258:web:d61328bd9d13784f1f7413',
    messagingSenderId: '533556977258',
    projectId: 'assetkeyapp',
    authDomain: 'assetkeyapp.firebaseapp.com',
    storageBucket: 'assetkeyapp.firebasestorage.app',
    measurementId: 'G-G7RLN4NZ62',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDNWJKrmYfvQdJ2SGqnMTGCusms_eLNPPw',
    appId: '1:533556977258:android:0ae2ff1361208d681f7413',
    messagingSenderId: '533556977258',
    projectId: 'assetkeyapp',
    storageBucket: 'assetkeyapp.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyCHJTAG6shWGpBEcL4VQsDGGdZ_22bdpqo',
    appId: '1:533556977258:ios:c1ce11a08ea35cb51f7413',
    messagingSenderId: '533556977258',
    projectId: 'assetkeyapp',
    storageBucket: 'assetkeyapp.firebasestorage.app',
    iosBundleId: 'com.example.assetkeyapp',
  );
}
