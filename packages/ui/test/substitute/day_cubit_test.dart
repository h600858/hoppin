import 'dart:async';

import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// DayCubit (step 9B). The data comes from FakeSubstituteData, the clock and
// the tick are the test's own, so nothing waits on real time.

void main() {
  late FakeSubstituteData data;
  late StreamController<void> ticks;
  late DateTime now;
  // 06:40 local on Thursday 19 November.
  final start = DateTime(2026, 11, 19, 6, 40);

  DayCubit build() => DayCubit(
    data: data,
    substituteId: 'sub-kari',
    clock: () => now,
    ticks: ticks.stream,
  );

  setUp(() {
    now = start;
    ticks = StreamController<void>.broadcast();
    final shift = testShift(
      startsAt: DateTime(2026, 11, 19, 8, 30),
      endsAt: DateTime(2026, 11, 19, 14),
    );
    data =
        FakeSubstituteData()
          ..offers = [testOffer('s1', expiresAt: DateTime(2026, 11, 19, 7))]
          ..shifts = {'s1': Doc('s1', shift)}
          ..schools = {'bjorkelia': testSchool()};
  });

  tearDown(() => ticks.close());

  test('starts loading on today, then shows the open offer', () async {
    final cubit = build();
    expect(cubit.state.status, DayStatus.loading);
    expect(cubit.state.day, LocalDate(2026, 11, 19));

    cubit.start();
    await _settle();
    expect(cubit.state.status, DayStatus.ready);
    final item = cubit.state.overview.items.single;
    expect(item.kind, DayItemKind.open);
    expect(item.schoolName, 'Bjørkelia skole');
    expect(cubit.state.overview.nextOpenOfferId, 's1_sub-kari');
    await cubit.close();
  });

  test('the row changes when someone else takes the shift', () async {
    final cubit = build()..start();
    await _settle();
    data.shifts = {
      's1': Doc(
        's1',
        testShift(status: ShiftStatus.claimed, assignedSubstituteId: 'sub-ola'),
      ),
    };
    data.changed();
    await _settle();
    expect(cubit.state.overview.items.single.kind, DayItemKind.taken);
    expect(cubit.state.overview.openCount, 0);
    await cubit.close();
  });

  test('the tick closes the offer at its deadline', () async {
    final cubit = build()..start();
    await _settle();
    now = DateTime(2026, 11, 19, 7);
    ticks.add(null);
    await _settle();
    expect(cubit.state.overview.items.single.kind, DayItemKind.closed);
    await cubit.close();
  });

  test('another day shows that day', () async {
    final cubit = build()..start();
    await _settle();
    cubit.selectDay(LocalDate(2026, 11, 20));
    expect(cubit.state.day, LocalDate(2026, 11, 20));
    expect(cubit.state.overview.items, isEmpty);
    // The open offer on Thursday still counts for the dark line.
    expect(cubit.state.overview.openCount, 1);
    await cubit.close();
  });

  test(
    'fails when the offers cannot be read, and starts over on retry',
    () async {
      final failing = _FailingData();
      final cubit = DayCubit(
        data: failing,
        substituteId: 'sub-kari',
        clock: () => now,
        ticks: ticks.stream,
      )..start();
      await _settle();
      expect(cubit.state.status, DayStatus.failed);

      failing.fail = false;
      await cubit.retry();
      await _settle();
      expect(cubit.state.status, DayStatus.ready);
      await cubit.close();
    },
  );
}

class _FailingData extends FakeSubstituteData {
  bool fail = true;

  @override
  Stream<List<Doc<Offer>>> watchOffers(String substituteId) =>
      fail
          ? Stream.error(Exception('offline'))
          : super.watchOffers(substituteId);

  test('builds Mine oppdrag from the same streams', () async {
    data.offers = [testOffer('s1', status: OfferStatus.accepted)];
    data.shifts = {
      's1': Doc(
        's1',
        testShift(
          startsAt: DateTime(2026, 11, 19, 8, 30),
          endsAt: DateTime(2026, 11, 19, 14),
          status: ShiftStatus.claimed,
          assignedSubstituteId: 'sub-kari',
        ),
      ),
    };
    final cubit = build()..start();
    await _settle();
    final item = cubit.state.myShifts.upcoming.single;
    expect(item.status, MyShiftStatus.waiting);
    expect(item.schoolName, 'Bjørkelia skole');
    expect(cubit.state.myShifts.thisWeek, 1);
    await cubit.close();
  });
}

/// Lets the streams deliver.
Future<void> _settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
