import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBWDGrdo4ZYwVFUfR7KFKxGLIPs2kcOcY0',
    appId: '1:56624690077:android:dcd09a83faf4d779483574',
    messagingSenderId: '56624690077',
    projectId: 'glassbox-96e5a',
    storageBucket: 'glassbox-96e5a.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBWDGrdo4ZYwVFUfR7KFKxGLIPs2kcOcY0',
    appId: '1:56624690077:android:dcd09a83faf4d779483574',
    messagingSenderId: '56624690077',
    projectId: 'glassbox-96e5a',
    storageBucket: 'glassbox-96e5a.firebasestorage.app',
  );
}
