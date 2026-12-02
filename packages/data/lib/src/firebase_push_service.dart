import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:domain/domain.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'innhopp_backend.dart';
import 'offer_notifications.dart';

/// [PushService] with Firebase Cloud Messaging (step 9).
///
/// After login: ask for permission and register with FCM. FCM answers with
/// the Firebase Installation ID (FID) in onRegistered, which goes to
/// registerPushToken (idType "fid"). A new FID later is sent too.
/// firebase_messaging 17 replaced getToken and onTokenRefresh with this, and
/// fcmPush already sends to FIDs.
///
/// Taps (step 9B): on Android the app draws the offer push itself, with the
/// buttons «Ja, jeg tar den» and «Kan ikke» (offer_notifications.dart), so a
/// tap comes from flutter_local_notifications. On iOS the system shows the
/// push, and a tap comes from FirebaseMessaging, without buttons until step
/// 12. Both end up in [taps].
///
/// Only works against a real Firebase project (step 12). In the emulator
/// there is no FCM: use [EmulatorPushService].
class FirebasePushService implements PushService {
  FirebasePushService({
    FirebaseMessaging? messaging,
    FirebaseFunctions? functions,
  }) : _messaging = messaging ?? FirebaseMessaging.instance,
       _functions = functions ?? InnhoppBackend.functions;

  /// Lets Firebase draw offers while the app is closed. Call once in main,
  /// before runApp, and only against a real project.
  static void registerBackgroundHandler() {
    FirebaseMessaging.onBackgroundMessage(innhoppBackgroundMessage);
  }

  /// The tap that started the app is read once per run, not again after a
  /// new login.
  static bool _launchRead = false;

  final FirebaseMessaging _messaging;
  final FirebaseFunctions _functions;
  final _taps = StreamController<PushTap>.broadcast();
  final List<StreamSubscription<Object?>> _subscriptions = [];
  FlutterLocalNotificationsPlugin? _notifications;

  @override
  Stream<PushTap> get taps => _taps.stream;

  @override
  Future<void> start() async {
    if (_subscriptions.isNotEmpty) {
      return;
    }
    final notifications = await initOfferNotifications(
      onTap: _onNotificationTap,
    );
    _notifications = notifications;
    final settings = await _messaging.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      // No push: she gets SMS instead, since no device is registered.
      return;
    }
    // Listen first, so the FID from register() is not missed.
    _subscriptions
      ..add(_messaging.onRegistered.listen(_register))
      ..add(FirebaseMessaging.onMessage.listen(_onForeground))
      ..add(FirebaseMessaging.onMessageOpenedApp.listen(_onOpened));
    await _messaging.register();
    if (!_launchRead) {
      _launchRead = true;
      final launch = await notifications.getNotificationAppLaunchDetails();
      final response = launch?.notificationResponse;
      if (launch != null &&
          launch.didNotificationLaunchApp &&
          response != null) {
        _onNotificationTap(response);
      }
      final initial = await _messaging.getInitialMessage();
      if (initial != null) {
        _onOpened(initial);
      }
    }
  }

  Future<void> _register(String fid) async {
    try {
      await _functions.httpsCallable('registerPushToken').call<Object?>({
        'idType': 'fid',
        'token': fid,
        'platform': _platform(),
      });
    } on FirebaseFunctionsException {
      // Tried again at the next start. Until then she gets SMS.
    }
  }

  /// A push while the app is open: no system notification comes, so draw it.
  void _onForeground(RemoteMessage message) {
    final notification = offerNotificationFrom(message.data);
    final plugin = _notifications;
    if (notification != null && plugin != null) {
      unawaited(showOfferNotification(plugin, notification));
    }
  }

  void _onNotificationTap(NotificationResponse response) {
    final tap = tapFromResponse(
      payload: response.payload,
      actionId: response.actionId,
    );
    if (tap != null) _taps.add(tap);
  }

  void _onOpened(RemoteMessage message) {
    final tap = tapFromData(message.data);
    if (tap != null) _taps.add(tap);
  }

  @override
  Future<void> stop() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
  }
}

/// [PushService] for the emulator, where there is no FCM. It registers a
/// stand-in device, so dispatch treats her as someone with the app: the push
/// goes to the log gateway, and SMS follows after two minutes unless the
/// offer is opened in the app. No push ever arrives.
class EmulatorPushService implements PushService {
  EmulatorPushService({required this.uid, FirebaseFunctions? functions})
    : _functions = functions ?? InnhoppBackend.functions;

  final String uid;
  final FirebaseFunctions _functions;
  final _taps = StreamController<PushTap>.broadcast();

  @override
  Stream<PushTap> get taps => _taps.stream;

  @override
  Future<void> start() async {
    await _functions.httpsCallable('registerPushToken').call<Object?>({
      'idType': 'token',
      'token': 'emulator-${_platform()}-$uid',
      'platform': _platform(),
    });
  }

  @override
  Future<void> stop() async {}
}

String _platform() {
  if (kIsWeb) return 'web';
  return defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
}
