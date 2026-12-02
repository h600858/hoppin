import 'package:domain/domain.dart';
import 'package:test/test.dart';

import 'support/builders.dart';

// buildMyShifts (step 9B2, "Mine oppdrag"). It is Thursday 19 November 2026,
// 06:40 local (05:40 UTC). Kari's shift s1 is today 08:30 to 14:00.

final _thursday = LocalDate(2026, 11, 19);
final _now = DateTime.utc(2026, 11, 19, 5, 40);

/// A shift of hers on [date], 08:30 to 14:00 local.
Shift _hers(
  LocalDate date, {
  ShiftStatus status = ShiftStatus.confirmed,
  String substituteId = 'sub-kari',
}) => testShift(
  date: date,
  startsAt: DateTime.utc(date.year, date.month, date.day, 7, 30),
  endsAt: DateTime.utc(date.year, date.month, date.day, 13),
  status: status,
  assignedSubstituteId: substituteId,
);

MyShifts _build({
  List<Doc<Offer>> offers = const [],
  Map<String, Shift> shifts = const {},
  List<Doc<Assignment>> assignments = const [],
  DateTime? now,
}) => buildMyShifts(
  MyShiftsInput(
    substituteId: 'sub-kari',
    today: _thursday,
    now: now ?? _now,
    offers: offers,
    shifts: shifts,
    assignments: assignments,
    schoolNames: const {'bjorkelia': 'Bjørkelia skole'},
  ),
);

void main() {
  group('what is hers', () {
    test('a confirmed shift, with its school', () {
      final mine = _build(
        shifts: {'s1': _hers(_thursday)},
        assignments: [testAssignment('s1')],
      );
      final item = mine.upcoming.single;
      expect(item.status, MyShiftStatus.confirmed);
      expect(item.schoolName, 'Bjørkelia skole');
      expect(item.offerId, isNull);
      expect(mine.past, isEmpty);
    });

    test('a yes in the undo window waits for confirmation', () {
      final mine = _build(
        offers: [testOffer('s1', status: OfferStatus.accepted)],
        shifts: {'s1': _hers(_thursday, status: ShiftStatus.claimed)},
      );
      final item = mine.upcoming.single;
      expect(item.status, MyShiftStatus.waiting);
      expect(item.offerId, 's1_sub-kari');
    });

    test('a shift assigned by an admin is confirmed', () {
      final mine = _build(
        shifts: {'s1': _hers(_thursday, status: ShiftStatus.manuallyAssigned)},
        assignments: [testAssignment('s1')],
      );
      expect(mine.upcoming.single.status, MyShiftStatus.confirmed);
    });

    test('leaves out offers that are not hers to keep', () {
      final mine = _build(
        offers: [
          // Open, not answered.
          testOffer('s1'),
          // She said yes, but undid it, and Ola took it.
          testOffer('s2', status: OfferStatus.accepted),
          testOffer('s3', status: OfferStatus.declined),
        ],
        shifts: {
          's1': testShift(),
          's2': _hers(_thursday, substituteId: 'sub-ola'),
          's3': testShift(),
        },
      );
      expect(mine.upcoming, isEmpty);
    });

    test('a cancelled assignment takes the shift away', () {
      final mine = _build(
        offers: [testOffer('s1', status: OfferStatus.accepted)],
        shifts: {'s1': _hers(_thursday)},
        assignments: [
          testAssignment('s1', cancelledAt: DateTime.utc(2026, 11, 19, 5)),
        ],
      );
      expect(mine.upcoming, isEmpty);
    });

    test('a withdrawn shift is left out, and so is one she cannot read', () {
      final mine = _build(
        shifts: {'s1': _hers(_thursday, status: ShiftStatus.withdrawn)},
        assignments: [testAssignment('s1'), testAssignment('s2')],
      );
      expect(mine.upcoming, isEmpty);
    });

    test('one item per shift, even with an offer and an assignment', () {
      final mine = _build(
        offers: [testOffer('s1', status: OfferStatus.accepted)],
        shifts: {'s1': _hers(_thursday)},
        assignments: [testAssignment('s1')],
      );
      expect(mine.upcoming, hasLength(1));
      // The assignment from the seed has no offer ID: the offer's is kept.
      expect(mine.upcoming.single.offerId, 's1_sub-kari');
    });
  });

  group('coming and past', () {
    test('a shift that has ended is done, the latest first', () {
      final monday = LocalDate(2026, 11, 16);
      final tuesday = LocalDate(2026, 11, 17);
      final mine = _build(
        shifts: {'s1': _hers(monday), 's2': _hers(tuesday)},
        assignments: [testAssignment('s1'), testAssignment('s2')],
      );
      expect(mine.upcoming, isEmpty);
      expect(mine.past.map((i) => i.shiftId), ['s2', 's1']);
      expect(mine.past.first.status, MyShiftStatus.done);
    });

    test('coming shifts in time order', () {
      final friday = LocalDate(2026, 11, 20);
      final mine = _build(
        shifts: {'s2': _hers(friday), 's1': _hers(_thursday)},
        assignments: [testAssignment('s2'), testAssignment('s1')],
      );
      expect(mine.upcoming.map((i) => i.shiftId), ['s1', 's2']);
    });

    test('the shift today becomes done when it ends', () {
      final mine = _build(
        shifts: {'s1': _hers(_thursday)},
        assignments: [testAssignment('s1')],
        now: DateTime.utc(2026, 11, 19, 13),
      );
      expect(mine.upcoming, isEmpty);
      expect(mine.past.single.status, MyShiftStatus.done);
    });

    test('past goes back 30 days', () {
      final old = LocalDate(2026, 10, 1);
      final mine = _build(
        shifts: {'s1': _hers(old)},
        assignments: [testAssignment('s1')],
      );
      expect(mine.past, isEmpty);
    });
  });

  test('counts her shifts Monday to Sunday this week', () {
    final mine = _build(
      shifts: {
        // Monday this week, past.
        's1': _hers(LocalDate(2026, 11, 16)),
        's2': _hers(_thursday),
        // Monday next week.
        's3': _hers(LocalDate(2026, 11, 23)),
      },
      assignments: [
        testAssignment('s1'),
        testAssignment('s2'),
        testAssignment('s3'),
      ],
    );
    expect(mine.thisWeek, 2);
  });
}
