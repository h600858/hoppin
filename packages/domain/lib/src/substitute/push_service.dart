/// Push in the app (step 9): register the device for the logged in person,
/// and tell which offers she opens a push for. The Firebase implementation
/// is FirebasePushService in packages/data. In the emulator there is no FCM,
/// so EmulatorPushService registers a stand-in device instead.
abstract interface class PushService {
  /// Asks for permission, registers the device with registerPushToken, and
  /// keeps it registered when the token changes. Safe to call again.
  Future<void> start();

  /// The offer ID of each push she taps, also the one that opened the app.
  Stream<String> get openedOffers;

  Future<void> stop();
}
