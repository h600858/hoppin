import '../models/substitute.dart';
import 'my_data.dart';

/// What the substitute does, through callables (step 9). The app never
/// writes to Firestore itself: the functions check every answer against the
/// rules and the schemas (decisions/0015).
abstract interface class SubstituteActions {
  /// Yes. [idempotencyKey] is made once per tap ([newIdempotencyKey]), so a
  /// retry after a lost connection gives the same answer instead of a second
  /// claim.
  Future<ClaimResult> claim(String offerId, {required String idempotencyKey});

  /// Undo a yes within the undo window. False when the window is over.
  Future<bool> undo(String offerId);

  Future<void> decline(String offerId, DeclineReason reason);

  /// She opened the push or the offer. Stops the SMS fallback.
  Future<void> markOpened(String offerId);

  /// Null when saved, or why not.
  Future<PreferencesRefusal?> updatePreferences(
    SubstitutePreferences preferences,
  );

  Future<UnavailableResult> setUnavailable(DateTime startsAt, DateTime endsAt);

  /// False when it was set by the school, or already gone.
  Future<bool> removeUnavailable(String availabilityId);

  Future<MyData> myData();
}

sealed class ClaimResult {
  const ClaimResult();
}

/// She has it, and may undo until [undoUntil].
final class ClaimAccepted extends ClaimResult {
  const ClaimAccepted(this.undoUntil);

  final DateTime undoUntil;
}

final class ClaimRejected extends ClaimResult {
  const ClaimRejected(this.reason);

  final ClaimRejection reason;
}

/// The reasons in ClaimShiftRejected in callables.json.
enum ClaimRejection {
  /// allerede_tatt: someone else was first.
  alreadyTaken('allerede_tatt'),

  /// utloept: past the deadline, or the offer is closed.
  expired('utloept'),

  /// ikke_din: not her offer.
  notYours('ikke_din');

  const ClaimRejection(this.value);

  final String value;
}

/// The reasons in DeclineOfferRequest in callables.json.
enum DeclineReason {
  /// «Kan ikke denne gangen».
  cannot('kan_ikke'),

  /// «Jeg er utilgjengelig hele dagen»: also marks the rest of the day.
  wholeDay('utilgjengelig_hele_dagen');

  const DeclineReason(this.value);

  final String value;
}

/// The refusals in UpdatePreferencesResponse in callables.json.
enum PreferencesRefusal {
  earliestAfterLatest('earliest_after_latest'),
  noWeekdays('no_weekdays');

  const PreferencesRefusal(this.value);

  final String value;
}

/// The refusals in SetUnavailableResponse in callables.json.
enum UnavailableRefusal {
  endsBeforeStart('ends_before_start'),
  inThePast('in_the_past'),
  tooLong('too_long');

  const UnavailableRefusal(this.value);

  final String value;
}

class UnavailableResult {
  const UnavailableResult({
    required this.refusal,
    required this.availabilityId,
    required this.declinedOfferIds,
    required this.conflictingShiftIds,
  });

  /// Null when the period was saved.
  final UnavailableRefusal? refusal;
  final String? availabilityId;

  /// Open offers in the period, now declined for her.
  final List<String> declinedOfferIds;

  /// Shifts she already has in the period. She should call the school.
  final List<String> conflictingShiftIds;
}

/// A call failed before the server could answer: no network, or the server
/// is down. The answer may or may not have arrived, so a claim is retried
/// with the same idempotency key.
class ActionFailure implements Exception {
  const ActionFailure(this.code);

  /// The callable's error code, such as unavailable or permission-denied.
  final String code;

  @override
  String toString() => 'ActionFailure($code)';
}
