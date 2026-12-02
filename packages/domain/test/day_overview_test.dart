import 'package:domain/domain.dart';
import 'package:test/test.dart';

import 'support/builders.dart';

// buildDayOverview (step 9B, "Dagen min"). Thursday 19 November 2026. It is
// 06:40 local (05:40 UTC), the offers went out 06:30 and close 07:00.

final _thursday = LocalDate(2026, 11, 19);
final _now = DateTime.utc(2026, 11, 19, 5, 40);

DayOverview _build({
  List<Doc<Offer>> offers = const [],
  Map<String, Shift> shifts = const {},
  List<Doc<Assignment>> assignments = const [],
  LocalDate? day,
  DateTime? now,
}) => buildDayOverview(
  DayInput(
    substituteId: 'sub-kari',
    day: day ?? _thursday,
    now: now ?? _now,
    offers: offers,
    shifts: shifts,
    assignments: assignments,
    schoolNames: const {'bjorkelia': 'Bjørkelia skole'},
  ),
);

void main() {
  group('the kind of each row', () {
    test('an open offer is open, with its deadline', () {
      final overview = _build(
        offers: [testOffer('s1')],
        shifts: {'s1': testShift()},
      );
      final item = overview.items.single;
      expect(item.kind, DayItemKind.open);
      expect(item.offerId, 's1_sub-kari');
      expect(item.schoolName, 'Bjørkelia skole');
      expect(item.deadline, DateTime.utc(2026, 11, 19, 6));
    });

    test('an offer past its deadline is closed, before the tick has run', () {
      final overview = _build(
        offers: [testOffer('s1')],
        shifts: {'s1': testShift()},
        now: DateTime.utc(2026, 11, 19, 6),
      );
      expect(overview.items.single.kind, DayItemKind.closed);
      expect(overview.items.single.deadline, isNull);
    });

    test('a yes on a shift she has is mine', () {
      for (final status in [
        ShiftStatus.claimed,
        ShiftStatus.confirmed,
        ShiftStatus.completed,
      ]) {
        final overview = _build(
          offers: [testOffer('s1', status: OfferStatus.accepted)],
          shifts: {
            's1': testShift(status: status, assignedSubstituteId: 'sub-kari'),
          },
        );
        expect(overview.items.single.kind, DayItemKind.mine, reason: '$status');
      }
    });

    test('a sent offer on a shift someone else has is taken', () {
      final overview = _build(
        offers: [testOffer('s1')],
        shifts: {
          's1': testShift(
            status: ShiftStatus.claimed,
            assignedSubstituteId: 'sub-ola',
          ),
        },
      );
      expect(overview.items.single.kind, DayItemKind.taken);
    });

    test('a superseded offer is taken', () {
      final overview = _build(
        offers: [testOffer('s1', status: OfferStatus.superseded)],
        shifts: {
          's1': testShift(
            status: ShiftStatus.confirmed,
            assignedSubstituteId: 'sub-ola',
          ),
        },
      );
      expect(overview.items.single.kind, DayItemKind.taken);
    });

    test('a no and an undo are declined', () {
      for (final status in [OfferStatus.declined, OfferStatus.undone]) {
        final overview = _build(
          offers: [testOffer('s1', status: status)],
          shifts: {'s1': testShift()},
        );
        expect(overview.items.single.kind, DayItemKind.declined);
      }
    });

    test('expired and withdrawn offers, and escalated shifts, are closed', () {
      expect(
        _build(
          offers: [testOffer('s1', status: OfferStatus.expired)],
          shifts: {'s1': testShift(status: ShiftStatus.escalated)},
        ).items.single.kind,
        DayItemKind.closed,
      );
      expect(
        _build(
          offers: [testOffer('s1', status: OfferStatus.withdrawn)],
          shifts: {'s1': testShift(status: ShiftStatus.withdrawn)},
        ).items.single.kind,
        DayItemKind.closed,
      );
      expect(
        _build(
          offers: [testOffer('s1')],
          shifts: {'s1': testShift(status: ShiftStatus.escalated)},
        ).items.single.kind,
        DayItemKind.closed,
      );
    });

    test('a shift an admin assigned to her is mine, without an offer', () {
      final overview = _build(
        assignments: [testAssignment('s1')],
        shifts: {
          's1': testShift(
            status: ShiftStatus.manuallyAssigned,
            assignedSubstituteId: 'sub-kari',
          ),
        },
      );
      expect(overview.items.single.kind, DayItemKind.mine);
      expect(overview.items.single.offerId, isNull);
    });

    test('a cancelled assignment is left out', () {
      final overview = _build(
        assignments: [
          testAssignment('s1', cancelledAt: DateTime.utc(2026, 11, 19, 6)),
        ],
        shifts: {'s1': testShift(status: ShiftStatus.cancelled)},
      );
      expect(overview.items, isEmpty);
    });
  });

  group('one row per shift', () {
    test('the assignment wins over the offer for the same shift', () {
      final overview = _build(
        offers: [testOffer('s1', status: OfferStatus.expired)],
        assignments: [testAssignment('s1')],
        shifts: {
          's1': testShift(
            status: ShiftStatus.manuallyAssigned,
            assignedSubstituteId: 'sub-kari',
          ),
        },
      );
      expect(overview.items.single.kind, DayItemKind.mine);
    });

    test('the newest offer wins when she was asked again', () {
      final overview = _build(
        offers: [
          testOffer(
            's1',
            id: 's1_sub-kari_w3',
            createdAt: DateTime.utc(2026, 11, 19, 6, 4),
            expiresAt: DateTime.utc(2026, 11, 19, 6, 19),
          ),
          testOffer('s1', status: OfferStatus.expired),
        ],
        shifts: {'s1': testShift()},
      );
      expect(overview.items.single.offerId, 's1_sub-kari_w3');
      expect(overview.items.single.kind, DayItemKind.open);
    });

    test('a shift she may no longer read is left out', () {
      expect(_build(offers: [testOffer('gone')]).items, isEmpty);
    });
  });

  group('the day and the order', () {
    test('shows only the chosen day, by the school date', () {
      final friday = LocalDate(2026, 11, 20);
      final overview = _build(
        offers: [testOffer('thu'), testOffer('fri')],
        shifts: {
          'thu': testShift(),
          'fri': testShift(
            date: friday,
            startsAt: DateTime.utc(2026, 11, 20, 7, 30),
            endsAt: DateTime.utc(2026, 11, 20, 13),
          ),
        },
      );
      expect(overview.items.map((i) => i.shiftId), ['thu']);
      expect(
        _build(
          offers: [testOffer('thu'), testOffer('fri')],
          shifts: {'thu': testShift(), 'fri': testShift(date: friday)},
          day: friday,
        ).items.map((i) => i.shiftId),
        ['fri'],
      );
    });

    test('rows are in time order, and what needs an answer comes first', () {
      final overview = _build(
        offers: [
          testOffer('late', status: OfferStatus.declined),
          testOffer('early-closed', status: OfferStatus.expired),
          testOffer('early-open'),
        ],
        shifts: {
          'late': testShift(startsAt: DateTime.utc(2026, 11, 19, 11)),
          'early-closed': testShift(),
          'early-open': testShift(),
        },
      );
      expect(overview.items.map((i) => i.shiftId), [
        'early-open',
        'early-closed',
        'late',
      ]);
    });
  });

  group('the summary', () {
    test('counts open offers on every day, with the earliest deadline', () {
      final overview = _build(
        offers: [
          testOffer('thu', expiresAt: DateTime.utc(2026, 11, 19, 6, 10)),
          testOffer('fri', expiresAt: DateTime.utc(2026, 11, 19, 6)),
          testOffer('no', status: OfferStatus.declined),
        ],
        shifts: {
          'thu': testShift(),
          'fri': testShift(date: LocalDate(2026, 11, 20)),
          'no': testShift(),
        },
      );
      expect(overview.openCount, 2);
      expect(overview.nextDeadline, DateTime.utc(2026, 11, 19, 6));
      expect(overview.nextOpenOfferId, 'fri_sub-kari');
    });

    test('marks days with an open offer or a shift of hers', () {
      final overview = _build(
        offers: [
          testOffer('thu'),
          testOffer('mon', status: OfferStatus.declined),
        ],
        assignments: [testAssignment('tue')],
        shifts: {
          'thu': testShift(),
          'mon': testShift(date: LocalDate(2026, 11, 23)),
          'tue': testShift(
            date: LocalDate(2026, 11, 24),
            status: ShiftStatus.manuallyAssigned,
            assignedSubstituteId: 'sub-kari',
          ),
        },
      );
      expect(overview.busyDays, {
        LocalDate(2026, 11, 19),
        LocalDate(2026, 11, 24),
      });
    });

    test('is empty with nothing', () {
      final overview = _build();
      expect(overview.items, isEmpty);
      expect(overview.openCount, 0);
      expect(overview.nextDeadline, isNull);
      expect(overview.busyDays, isEmpty);
    });
  });
}
