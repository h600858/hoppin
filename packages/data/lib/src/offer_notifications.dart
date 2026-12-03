import 'package:domain/domain.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

// The offer push the app draws itself (step 9B, decisions/0016).
//
// On Android, FCM sends offers as data only (fcmPush in
// functions/src/dispatch/gateways.ts). Android then shows nothing by itself,
// and the app shows the notification with two buttons, «Ja, jeg tar den» and
// «Kan ikke». When the app is closed or in the background, that happens in
// [innhoppBackgroundMessage], which Firebase runs in a separate isolate;
// when it is open, in FirebasePushService.
//
// A button opens the app on the offer with the answer given (2a): the app
// keeps her login, so there is no new login, and the offer screen shows what
// happened, also when someone else was first. Answering in the background
// without opening the app (2b) waits until it can be tested on real phones.
//
// The texts on the buttons are here, not in package:ui, since the background
// isolate cannot reach the widgets. They match SubstituteTexts.

/// Android's channel for offers. Shown in the phone's settings for the app.
const offerChannelId = 'offers';
const _channelName = 'Forespørsler om vikaroppdrag';
const _channelDescription = 'Når en skole spør om du kan ta et oppdrag.';

/// The IDs of the buttons, as NotificationResponse.actionId gives them back.
const yesActionId = 'yes';
const noActionId = 'no';

/// What the app shows for a push, read from its data.
class OfferNotification {
  const OfferNotification({
    required this.offerId,
    required this.title,
    required this.body,
    required this.withButtons,
  });

  final String offerId;
  final String title;
  final String body;

  /// An open offer gets buttons. The notice that it closed does not.
  final bool withButtons;

  /// The same offer always gets the same ID, also in the background isolate,
  /// so the closed notice replaces the offer instead of standing beside it.
  int get id => notificationIdFor(offerId);
}

/// Null for pushes the app does not draw (kind other than offer or
/// offer_closed, or missing fields).
OfferNotification? offerNotificationFrom(Map<String, dynamic> data) {
  final kind = data['kind'];
  final offerId = data['offerId'];
  final title = data['title'];
  final body = data['body'];
  if ((kind != 'offer' && kind != 'offer_closed') ||
      offerId is! String ||
      offerId.isEmpty ||
      title is! String ||
      body is! String) {
    return null;
  }
  return OfferNotification(
    offerId: offerId,
    title: title,
    body: body,
    withButtons: kind == 'offer',
  );
}

/// A stable notification ID for an offer: FNV-1a over the characters,
/// positive and within 31 bits. String.hashCode is not promised to be the
/// same in every isolate and every run.
int notificationIdFor(String offerId) {
  var hash = 0x811c9dc5;
  for (final unit in offerId.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}

/// The tap from a local notification: the payload is the offer ID, and the
/// action ID tells which button, if any.
PushTap? tapFromResponse({
  required String? payload,
  required String? actionId,
}) {
  if (payload == null || payload.isEmpty) return null;
  final action = switch (actionId) {
    yesActionId => PushAction.yes,
    noActionId => PushAction.no,
    _ => PushAction.open,
  };
  return PushTap(payload, action);
}

/// The tap from a push the system showed itself: the offer push on iOS
/// (only open, no buttons yet), and the covered push to staff.
PushTap? tapFromData(Map<String, dynamic> data) {
  final offerId = data['offerId'];
  final kind = data['kind'];
  // To staff: every lesson is covered (step 10B). Opens her absences.
  if (kind == 'covered') {
    return const PushTap.myAbsences();
  }
  if ((kind == 'offer' || kind == 'offer_closed') &&
      offerId is String &&
      offerId.isNotEmpty) {
    return PushTap(offerId);
  }
  return null;
}

const _settings = InitializationSettings(
  android: AndroidInitializationSettings('@mipmap/ic_launcher'),
  // FirebaseMessaging asks for permission, not this plugin.
  iOS: DarwinInitializationSettings(
    requestAlertPermission: false,
    requestBadgePermission: false,
    requestSoundPermission: false,
  ),
);

/// Gets the plugin ready. [onTap] is left out in the background isolate,
/// where nobody listens; a tap there opens the app, which reads it from
/// getNotificationAppLaunchDetails or its own onTap.
Future<FlutterLocalNotificationsPlugin> initOfferNotifications({
  void Function(NotificationResponse response)? onTap,
}) async {
  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(_settings, onDidReceiveNotificationResponse: onTap);
  return plugin;
}

Future<void> showOfferNotification(
  FlutterLocalNotificationsPlugin plugin,
  OfferNotification notification,
) {
  final android = AndroidNotificationDetails(
    offerChannelId,
    _channelName,
    channelDescription: _channelDescription,
    // Time critical: show on top, with sound.
    importance: Importance.max,
    priority: Priority.high,
    category: AndroidNotificationCategory.message,
    actions:
        notification.withButtons
            ? const [
              // showsUserInterface: the app opens, logged in, and sends the
              // answer from the offer screen.
              AndroidNotificationAction(
                yesActionId,
                'Ja, jeg tar den',
                showsUserInterface: true,
              ),
              AndroidNotificationAction(
                noActionId,
                'Kan ikke',
                showsUserInterface: true,
              ),
            ]
            : null,
  );
  return plugin.show(
    notification.id,
    notification.title,
    notification.body,
    NotificationDetails(
      android: android,
      iOS: const DarwinNotificationDetails(),
    ),
    payload: notification.offerId,
  );
}

/// Firebase runs this for a data push when the app is closed or in the
/// background (Android). It must be a top level function. It only draws the
/// notification: no Firebase calls, so Firebase need not be started here.
@pragma('vm:entry-point')
Future<void> innhoppBackgroundMessage(RemoteMessage message) async {
  final notification = offerNotificationFrom(message.data);
  if (notification == null) return;
  try {
    final plugin = await initOfferNotifications();
    await showOfferNotification(plugin, notification);
  } on Object catch (error) {
    // Nothing to show it to. The SMS fallback still runs on the server.
    debugPrint('Offer notification failed: $error');
  }
}
