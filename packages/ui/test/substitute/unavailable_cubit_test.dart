import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// UnavailableCubit and periodFor (step 9B2). Times are built as local
// DateTimes, so the tests pass in every time zone. It is 06:40 on Thursday
// 19 November.

void main() {
  final now = DateTime(2026, 11, 19, 6, 40);
  late FakeSubstituteActions actions;

  UnavailableCubit build() =>
      UnavailableCubit(actions: actions, clock: () => now);

  setUp(() => actions = FakeSubstituteActions());

  String utc(DateTime t) => t.toUtc().toIso8601String();

  group('periodFor', () {
    test('the rest of today runs from now to midnight', () {
      final p = periodFor(UnavailableChoice.restOfToday, now);
      expect(p.startsAt, now);
      expect(p.endsAt, DateTime(2026, 11, 20));
    });

    test('tomorrow is the whole of Friday', () {
      final p = periodFor(UnavailableChoice.tomorrow, now);
      expect(p.startsAt, DateTime(2026, 11, 20));
      expect(p.endsAt, DateTime(2026, 11, 21));
    });

    test(
      'picked days run from the first midnight to the one after the last',
      () {
        final p = periodFor(
          UnavailableChoice.days,
          now,
          first: LocalDate(2026, 11, 23),
          last: LocalDate(2026, 11, 25),
        );
        expect(p.startsAt, DateTime(2026, 11, 23));
        expect(p.endsAt, DateTime(2026, 11, 26));
      },
    );
  });

  test('saves the rest of today by default', () async {
    final cubit = build();
    await cubit.save();
    expect(actions.calls, [
      'setUnavailable ${utc(now)} ${utc(DateTime(2026, 11, 20))}',
    ]);
    expect(cubit.state.status, SaveStatus.saved);
  });

  test('tells what the server did with offers and shifts', () async {
    actions.unavailableResult = const UnavailableResult(
      refusal: null,
      availabilityId: 'av-1',
      declinedOfferIds: ['o1', 'o2'],
      conflictingShiftIds: ['s9'],
    );
    final cubit = build()..choose(UnavailableChoice.tomorrow);
    await cubit.save();
    expect(cubit.state.declined, 2);
    expect(cubit.state.conflicts, 1);
  });

  test('picking days needs the days before it can save', () async {
    final cubit = build()..choose(UnavailableChoice.days);
    expect(cubit.state.complete, isFalse);
    await cubit.save();
    expect(actions.calls, isEmpty);

    cubit.pickDays(LocalDate(2026, 11, 23), LocalDate(2026, 11, 24));
    expect(cubit.state.complete, isTrue);
    await cubit.save();
    expect(actions.calls.single, startsWith('setUnavailable'));
  });

  test('shows the refusal, and a failure', () async {
    actions.unavailableResult = const UnavailableResult(
      refusal: UnavailableRefusal.tooLong,
      availabilityId: null,
      declinedOfferIds: [],
      conflictingShiftIds: [],
    );
    final cubit = build();
    await cubit.save();
    expect(cubit.state.status, SaveStatus.refused);
    expect(cubit.state.refusal, UnavailableRefusal.tooLong);

    actions.failure = const ActionFailure('unavailable');
    await cubit.save();
    expect(cubit.state.status, SaveStatus.failed);
  });

  test('removes a period, and says when it could not', () async {
    final cubit = build();
    await cubit.remove('av-1');
    expect(actions.calls, ['removeUnavailable av-1']);
    expect(cubit.state.removeFailed, isFalse);
    expect(cubit.state.removing, isNull);

    actions.removeResult = false;
    await cubit.remove('av-2');
    expect(cubit.state.removeFailed, isTrue);
  });
}
