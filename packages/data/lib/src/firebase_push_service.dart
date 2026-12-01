import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:domain/domain.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'innhopp_backend.dart';

/// [PushService] with Firebase Cloud Messaging (step 9).
///
/// After login: ask for permission, get the FCM registration token, and send
/// it to registerPushToken (idType "token"). The token can change, so every
/// new one is sent too. A tap on a push carries the offer ID in its data
/// (kind "offer"), from fcmPush in functions/src/dispatch/gateways.ts.
///
/// Only works against a real Firebase project (step 12). In the emulator
/// there is no FCM: use [EmulatorPushService].
class FirebasePushService implements PushService {
  FirebasePushService({FirebaseMessaging? messaging, FirebaseFunctions? functions})
    : _messaging = messaging ?? FirebaseMessaging.instance,
      _functions = functions ?? InnhoppBackend.functions;

  final FirebaseMessaging _messaging;
  final FirebaseFunctions _functions;
  final _opened = StreamController<String>.broadcast();
  final List<StreamSubscription<Object?>> _subscriptions = [];

  @override
  Stream<String> get openedOffers => _opened.stream;

  @override
  Future<void> start() async {
    if (_subscriptions.isNotEmpty) {
      return;
    }
    final settings = await _messaging.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      // No push: she gets SMS instead, since no device is registered.
      return;
    }
    final token = await _messaging.getToken();
    if (token != null) {
      await _register(token);
    }
    _subscriptions
      ..add(_messaging.onTokenRefresh.listen(_register))
      ..add(FirebaseMessaging.onMessageOpenedApp.listen(_onOpened));
    final initial = await _messaging.getInitialMessage();
    if (initial != null) {
      _onOpened(initial);
    }
  }

  Future<void> _register(String token) async {
    await _functions.httpsCallable('registerPushToken').call<Object?>({
      'idType': 'token',
      'token': token,
      'platform': _platform(),
    });
  }

  void _onOpened(RemoteMessage message) {
    final offerId = message.data['offerId'];
    if (message.data['kind'] == 'offer' && offerId is String && offerId.isNotEmpty) {
      _opened.add(offerId);
    }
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
  final _opened = StreamController<String>.broadcast();

  @override
  Stream<String> get openedOffers => _opened.stream;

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
