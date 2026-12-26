import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions ainda não foi configurado para esta plataforma.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions não é suportado nesta plataforma.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyA4ng_2QXGucTFIxeV-IM7s1ZSBG6goqMQ',
    appId: '1:778439872636:web:bb353dca181a2abec539f9',
    messagingSenderId: '778439872636',
    projectId: 'saborja-delivery-582',
    authDomain: 'saborja-delivery-582.firebaseapp.com',
    storageBucket: 'saborja-delivery-582.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCiETaX_oBfkUQCIpOsF2M1nDb6rQ3I0zw',
    appId: '1:778439872636:android:2523e949dfd98801c539f9',
    messagingSenderId: '778439872636',
    projectId: 'saborja-delivery-582',
    storageBucket: 'saborja-delivery-582.firebasestorage.app',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyA4ng_2QXGucTFIxeV-IM7s1ZSBG6goqMQ',
    appId: '1:778439872636:web:bb353dca181a2abec539f9',
    messagingSenderId: '778439872636',
    projectId: 'saborja-delivery-582',
    authDomain: 'saborja-delivery-582.firebaseapp.com',
    storageBucket: 'saborja-delivery-582.firebasestorage.app',
  );
}
