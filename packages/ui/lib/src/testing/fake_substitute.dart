import 'dart:async';

import 'package:domain/domain.dart';

/// A [SubstituteData] for tests, with no Firebase. Set the fields, then call
/// [changed] to push the new values to everyone listening, as Firestore
/// would after a write.
class FakeSubstituteData implements SubstituteData {
  List<Doc<Offer>> offers = [];
  Map<String, Doc<Shift>> shifts = {};
  List<Doc<Assignment>> assignments = [];
  List<Doc<Availability>> availability = [];
  Substitute? profile;
  SubstituteStats? stats;
  Map<String, School> schools = {};

  final _changes = StreamController<void>.broadcast();

  /// Sends the current values to every open stream.
  void changed() => _changes.add(null);

  /// A StreamController, not an async* generator: cancelling a generator
  /// that waits in `await for` only completes when the next change comes,
  /// so `cubit.close()` would hang in the tests.
  Stream<T> _watch<T>(T Function() read) {
    StreamSubscription<void>? changes;
    late final StreamController<T> controller;
    controller = StreamController<T>(
      onListen: () {
        controller.add(read());
        changes = _changes.stream.listen((_) => controller.add(read()));
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream;
  }

  @override
  Stream<List<Doc<Offer>>> watchOffers(String substituteId) => _watch(
    () => [
      for (final offer in offers)
        if (offer.data.substituteId == substituteId &&
            offer.data.status != OfferStatus.queued)
          offer,
    ],
  );

  @override
  Stream<Doc<Shift>?> watchShift(String shiftId) =>
      _watch(() => shifts[shiftId]);

  @override
  Stream<List<Doc<Assignment>>> watchAssignments(String substituteId) => _watch(
    () => [
      for (final a in assignments)
        if (a.data.substituteId == substituteId) a,
    ],
  );

  @override
  Stream<List<Doc<Availability>>> watchAvailability(String substituteId) =>
      _watch(
        () => [
          for (final a in availability)
            if (a.data.substituteId == substituteId) a,
        ],
      );

  @override
  Stream<Substitute?> watchProfile(String substituteId) =>
      _watch(() => profile);

  @override
  Stream<SubstituteStats?> watchStats(String substituteId) =>
      _watch(() => stats);

  @override
  Stream<School?> watchSchool(String schoolId) =>
      _watch(() => schools[schoolId]);
}

/// A [SubstituteActions] for tests. Set the results; [calls] records what
/// was asked, in order, as readable strings.
class FakeSubstituteActions implements SubstituteActions {
  ClaimResult claimResult = ClaimAccepted(DateTime.utc(2026, 11, 19, 5, 32));
  bool undoResult = true;
  PreferencesRefusal? preferencesResult;
  UnavailableResult unavailableResult = const UnavailableResult(
    refusal: null,
    availabilityId: 'av-1',
    declinedOfferIds: [],
    conflictingShiftIds: [],
  );
  bool removeResult = true;
  MyData? myDataResult;

  /// When set, every call throws it.
  ActionFailure? failure;

  final List<String> calls = [];

  void _check() {
    final failure = this.failure;
    if (failure != null) throw failure;
  }

  @override
  Future<ClaimResult> claim(
    String offerId, {
    required String idempotencyKey,
  }) async {
    calls.add('claim $offerId $idempotencyKey');
    _check();
    return claimResult;
  }

  @override
  Future<bool> undo(String offerId) async {
    calls.add('undo $offerId');
    _check();
    return undoResult;
  }

  @override
  Future<void> decline(String offerId, DeclineReason reason) async {
    calls.add('decline $offerId ${reason.value}');
    _check();
  }

  @override
  Future<void> markOpened(String offerId) async {
    calls.add('markOpened $offerId');
    _check();
  }

  @override
  Future<PreferencesRefusal?> updatePreferences(
    SubstitutePreferences preferences,
  ) async {
    calls.add('updatePreferences');
    _check();
    return preferencesResult;
  }

  @override
  Future<UnavailableResult> setUnavailable(
    DateTime startsAt,
    DateTime endsAt,
  ) async {
    calls.add(
      'setUnavailable ${startsAt.toUtc().toIso8601String()} ${endsAt.toUtc().toIso8601String()}',
    );
    _check();
    return unavailableResult;
  }

  @override
  Future<bool> removeUnavailable(String availabilityId) async {
    calls.add('removeUnavailable $availabilityId');
    _check();
    return removeResult;
  }

  @override
  Future<MyData> myData() async {
    calls.add('myData');
    _check();
    final result = myDataResult;
    if (result == null) {
      throw StateError('Set FakeSubstituteActions.myDataResult first');
    }
    return result;
  }
}

/// A [PushService] for tests: call [tap] to act as if she tapped a push, or
/// one of its buttons.
class FakePushService implements PushService {
  final _taps = StreamController<PushTap>.broadcast();
  bool started = false;

  void tap(String offerId, [PushAction action = PushAction.open]) =>
      _taps.add(PushTap(offerId, action));

  /// A tap on «Timene dine er dekket» (step 10B).
  void tapCovered() => _taps.add(const PushTap.myAbsences());

  @override
  Stream<PushTap> get taps => _taps.stream;

  @override
  Future<void> start() async {
    started = true;
  }

  @override
  Future<void> stop() async {
    started = false;
  }
}
