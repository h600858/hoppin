import 'dart:async';

import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// OfferAnswerCubit (step 9B). The offer went out 06:30 and closes 07:00.
// It is 06:40. Data, actions, clock and tick are all fakes.

const _offerId = 's1_sub-kari';

void main() {
  late FakeSubstituteData data;
  late FakeSubstituteActions actions;
  late StreamController<void> ticks;
  late DateTime now;
  var keys = 0;

  OfferAnswerCubit build() => OfferAnswerCubit(
    data: data,
    actions: actions,
    substituteId: 'sub-kari',
    offerId: _offerId,
    clock: () => now,
    ticks: ticks.stream,
    newKey: () => 'key-${++keys}',
  );

  OfferReady ready(OfferAnswerCubit cubit) => cubit.state as OfferReady;

  setUp(() {
    keys = 0;
    now = DateTime.utc(2026, 11, 19, 5, 40);
    ticks = StreamController<void>.broadcast();
    actions = FakeSubstituteActions();
    data =
        FakeSubstituteData()
          ..offers = [testOffer('s1')]
          ..shifts = {'s1': Doc('s1', testShift())}
          ..schools = {'bjorkelia': testSchool()};
  });

  tearDown(() => ticks.close());

  /// What happens on the server after a yes.
  void serverClaimed() {
    data.offers = [testOffer('s1', status: OfferStatus.accepted)];
    data.shifts = {
      's1': Doc(
        's1',
        testShift(
          status: ShiftStatus.claimed,
          assignedSubstituteId: 'sub-kari',
        ),
      ),
    };
    data.changed();
  }

  group('reading the offer', () {
    test('shows the open offer, and tells the server it was opened', () async {
      final cubit = build()..start();
      await _settle();
      final state = ready(cubit);
      expect(state.phase, OfferPhase.open);
      expect(state.details.schoolName, 'Bjørkelia skole');
      expect(state.deadline, DateTime.utc(2026, 11, 19, 6));
      expect(actions.calls, ['markOpened $_offerId']);
      await cubit.close();
    });

    test('says not found for an offer that is not among hers', () async {
      data.offers = [];
      final cubit = build()..start();
      await _settle();
      expect(cubit.state, isA<OfferNotFound>());
      await cubit.close();
    });

    test('changes to taken the moment someone else is first', () async {
      final cubit = build()..start();
      await _settle();
      data.shifts = {
        's1': Doc(
          's1',
          testShift(
            status: ShiftStatus.claimed,
            assignedSubstituteId: 'sub-ola',
          ),
        ),
      };
      data.changed();
      await _settle();
      expect(ready(cubit).phase, OfferPhase.taken);
      await cubit.close();
    });

    test('closes at the deadline', () async {
      final cubit = build()..start();
      await _settle();
      now = DateTime.utc(2026, 11, 19, 6);
      ticks.add(null);
      await _settle();
      expect(ready(cubit).phase, OfferPhase.closed);
      await cubit.close();
    });
  });

  group('yes', () {
    test('is shown as hers at once, with the undo window', () async {
      actions.claimResult = ClaimAccepted(DateTime.utc(2026, 11, 19, 5, 41));
      final cubit = build()..start();
      await _settle();
      await cubit.accept();
      expect(actions.calls.last, 'claim $_offerId key-1');
      final state = ready(cubit);
      // Firestore has not caught up yet, but the screen does not flicker back.
      expect(state.phase, OfferPhase.yours);
      expect(state.undoUntil, DateTime.utc(2026, 11, 19, 5, 41));
      await cubit.close();
    });

    test('keeps the undo window until it runs out', () async {
      actions.claimResult = ClaimAccepted(DateTime.utc(2026, 11, 19, 5, 41));
      final cubit = build()..start();
      await _settle();
      await cubit.accept();
      serverClaimed();
      await _settle();
      expect(ready(cubit).undoUntil, isNotNull);
      now = DateTime.utc(2026, 11, 19, 5, 41);
      ticks.add(null);
      await _settle();
      expect(ready(cubit).phase, OfferPhase.yours);
      expect(ready(cubit).undoUntil, isNull);
      await cubit.close();
    });

    test('shows taken when the server says someone else was first', () async {
      actions.claimResult = const ClaimRejected(ClaimRejection.alreadyTaken);
      final cubit = build()..start();
      await _settle();
      await cubit.accept();
      expect(ready(cubit).phase, OfferPhase.taken);
      await cubit.close();
    });

    test('shows closed when the server says it ran out', () async {
      actions.claimResult = const ClaimRejected(ClaimRejection.expired);
      final cubit = build()..start();
      await _settle();
      await cubit.accept();
      expect(ready(cubit).phase, OfferPhase.closed);
      await cubit.close();
    });

    test('a failed yes can be sent again, with the same key', () async {
      actions.failure = const ActionFailure('unavailable');
      final cubit = build()..start();
      await _settle();
      await cubit.accept();
      expect(ready(cubit).failed, isTrue);
      expect(ready(cubit).phase, OfferPhase.open);

      actions.failure = null;
      await cubit.accept();
      expect(ready(cubit).failed, isFalse);
      expect(actions.calls.where((c) => c.startsWith('claim')), [
        'claim $_offerId key-1',
        'claim $_offerId key-1',
      ]);
      await cubit.close();
    });

    test('a second press while sending does nothing', () async {
      final cubit = build()..start();
      await _settle();
      final first = cubit.accept();
      await cubit.accept();
      await first;
      expect(actions.calls.where((c) => c.startsWith('claim')), hasLength(1));
      await cubit.close();
    });
  });

  group('undo', () {
    test('undoes a yes within the window', () async {
      actions.claimResult = ClaimAccepted(DateTime.utc(2026, 11, 19, 5, 41));
      final cubit = build()..start();
      await _settle();
      await cubit.accept();
      serverClaimed();
      await _settle();
      await cubit.undo();
      expect(actions.calls.last, 'undo $_offerId');
      expect(ready(cubit).phase, OfferPhase.undone);
      await cubit.close();
    });

    test('too late: stays hers, without the undo button', () async {
      actions
        ..claimResult = ClaimAccepted(DateTime.utc(2026, 11, 19, 5, 41))
        ..undoResult = false;
      final cubit = build()..start();
      await _settle();
      await cubit.accept();
      serverClaimed();
      await _settle();
      await cubit.undo();
      expect(ready(cubit).phase, OfferPhase.yours);
      expect(ready(cubit).undoUntil, isNull);
      await cubit.close();
    });
  });

  group('no', () {
    test('declines, also for the whole day', () async {
      final cubit = build()..start();
      await _settle();
      await cubit.decline(DeclineReason.wholeDay);
      expect(actions.calls.last, 'decline $_offerId utilgjengelig_hele_dagen');
      expect(ready(cubit).phase, OfferPhase.declined);
      await cubit.close();
    });

    test('cannot decline what is no longer open', () async {
      data.offers = [testOffer('s1', status: OfferStatus.expired)];
      final cubit = build()..start();
      await _settle();
      await cubit.decline(DeclineReason.cannot);
      expect(actions.calls, ['markOpened $_offerId']);
      await cubit.close();
    });
  });

  group('an answer from the push', () {
    test('yes is given as soon as the offer is read', () async {
      final cubit = build()..start(answer: PushAnswer.yes);
      await _settle();
      expect(actions.calls, ['markOpened $_offerId', 'claim $_offerId key-1']);
      expect(ready(cubit).phase, OfferPhase.yours);
      await cubit.close();
    });

    test('no is given as soon as the offer is read', () async {
      final cubit = build()..start(answer: PushAnswer.no);
      await _settle();
      expect(actions.calls.last, 'decline $_offerId kan_ikke');
      await cubit.close();
    });

    test(
      'nothing is sent when the offer was taken before she pressed',
      () async {
        data.shifts = {
          's1': Doc(
            's1',
            testShift(
              status: ShiftStatus.claimed,
              assignedSubstituteId: 'sub-ola',
            ),
          ),
        };
        final cubit = build()..start(answer: PushAnswer.yes);
        await _settle();
        expect(actions.calls, ['markOpened $_offerId']);
        expect(ready(cubit).phase, OfferPhase.taken);
        await cubit.close();
      },
    );

    test('is given once, not again on the next change', () async {
      final cubit = build()..start(answer: PushAnswer.yes);
      await _settle();
      data.changed();
      await _settle();
      expect(actions.calls.where((c) => c.startsWith('claim')), hasLength(1));
      await cubit.close();
    });
  });

  group('phaseOf', () {
    const me = 'sub-kari';
    final now = DateTime.utc(2026, 11, 19, 5, 40);

    test('reads every status', () {
      Shift claimedBy(String id) =>
          testShift(status: ShiftStatus.claimed, assignedSubstituteId: id);
      expect(
        phaseOf(testOffer('s').data, testShift(), me, now),
        OfferPhase.open,
      );
      expect(
        phaseOf(
          testOffer('s', status: OfferStatus.accepted).data,
          claimedBy(me),
          me,
          now,
        ),
        OfferPhase.yours,
      );
      expect(
        phaseOf(testOffer('s').data, claimedBy('sub-ola'), me, now),
        OfferPhase.taken,
      );
      expect(
        phaseOf(
          testOffer('s', status: OfferStatus.undone).data,
          testShift(),
          me,
          now,
        ),
        OfferPhase.undone,
      );
      expect(
        phaseOf(
          testOffer('s', status: OfferStatus.withdrawn).data,
          testShift(status: ShiftStatus.withdrawn),
          me,
          now,
        ),
        OfferPhase.closed,
      );
    });
  });
}

/// Lets the streams deliver.
Future<void> _settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
