/// Push in the app (step 9): register the device for the logged in person,
/// and tell which offers she taps a push for, and with which button. The
/// Firebase implementation is FirebasePushService in packages/data. In the
/// emulator there is no FCM, so EmulatorPushService registers a stand-in
/// device instead.
abstract interface class PushService {
  /// Asks for permission, registers the device with registerPushToken, and
  /// keeps it registered when the token changes. Safe to call again.
  Future<void> start();

  /// Every tap on a push about an offer, also the one that opened the app.
  Stream<PushTap> get taps;

  Future<void> stop();
}

/// What she pressed in the push (step 9B). On Android the offer push has two
/// buttons; on iOS only the push itself, until step 12.
enum PushAction {
  /// The push itself: open the offer.
  open,

  /// «Ja, jeg tar den».
  yes,

  /// «Kan ikke».
  no,
}

final class PushTap {
  const PushTap(this.offerId, [this.action = PushAction.open]);

  final String offerId;
  final PushAction action;

  @override
  bool operator ==(Object other) =>
      other is PushTap && other.offerId == offerId && other.action == action;

  @override
  int get hashCode => Object.hash(offerId, action);

  @override
  String toString() => 'PushTap($offerId, ${action.name})';
}
