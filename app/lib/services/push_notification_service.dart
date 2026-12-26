import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugPrint, defaultTargetPlatform, kIsWeb;

import 'app_services.dart';

class ForegroundPushNotice {
  const ForegroundPushNotice({
    required this.title,
    required this.body,
    this.data = const {},
  });

  final String title;
  final String body;
  final Map<String, dynamic> data;
}

abstract class PushNotificationService {
  Stream<ForegroundPushNotice> get foregroundNotices;

  Future<void> initializeForUser({
    required String uid,
    required String role,
  });

  Future<void> dispose();
}

class NoOpPushNotificationService implements PushNotificationService {
  @override
  Stream<ForegroundPushNotice> get foregroundNotices =>
      const Stream<ForegroundPushNotice>.empty();

  @override
  Future<void> initializeForUser({
    required String uid,
    required String role,
  }) async {}

  @override
  Future<void> dispose() async {}
}

class FirebasePushNotificationService implements PushNotificationService {
  static const String _webVapidKey = String.fromEnvironment(
    'FCM_VAPID_KEY',
    defaultValue: '',
  );

  final _noticeController = StreamController<ForegroundPushNotice>.broadcast();
  StreamSubscription<RemoteMessage>? _fgSub;
  StreamSubscription<String>? _tokenSub;
  String? _initializedUid;

  @override
  Stream<ForegroundPushNotice> get foregroundNotices =>
      _noticeController.stream;

  String get _platformTag {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.android:
        return 'android';
      default:
        return 'desktop';
    }
  }

  @override
  Future<void> initializeForUser({
    required String uid,
    required String role,
  }) async {
    if (_initializedUid == uid) return;
    _initializedUid = uid;

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      await _tokenSub?.cancel();
      _tokenSub = messaging.onRegistered.listen((nextToken) {
        if (nextToken.trim().isNotEmpty) {
          AppServices.firestore
              .updateUserFcmToken(
                uid,
                nextToken.trim(),
                platform: _platformTag,
              )
              .catchError((_) {});
        }
      });

      if (!kIsWeb || _webVapidKey.isNotEmpty) {
        await messaging.register();
      }

      if (!kIsWeb) {
        try {
          await messaging.subscribeToTopic('all_users');
          await messaging.subscribeToTopic('role_$role');
        } catch (_) {}
      }

      await _fgSub?.cancel();
      _fgSub = FirebaseMessaging.onMessage.listen((message) {
        final title = message.notification?.title ?? 'TrazAi';
        final body = message.notification?.body ?? '';
        debugPrint('Push recebido em primeiro plano: $title');
        AppServices.sound.playNewOrderAlert();
        if (body.isNotEmpty || title.isNotEmpty) {
          _noticeController.add(
            ForegroundPushNotice(
              title: title,
              body: body,
              data: message.data,
            ),
          );
        }
      });
    } catch (e) {
      debugPrint(
        'PushNotificationService aviso (ignorado offline/emulador): $e',
      );
    }
  }

  @override
  Future<void> dispose() async {
    await _fgSub?.cancel();
    await _tokenSub?.cancel();
    _initializedUid = null;
  }
}
