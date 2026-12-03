import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// StaffHomeCubit (step 10B). It is 06:40 local on Thursday 19 November.

void main() {
  late FakeStaffData data;

  StaffHomeCubit build() => StaffHomeCubit(
    data: data,
    staffId: 'staff-5a',
    clock: () => DateTime(2026, 11, 19, 6, 40),
  );

  setUp(() {
    data =
        FakeStaffData()
          ..profile = testStaff()
          ..absences = [testAbsence()]
          ..shifts = [
            testAbsenceShift(),
            testAbsenceShift(
              id: 'abs-eva_2026-11-19_laerer_b',
              start: '12:15',
              end: '13:00',
              className: '6A',
              subject: Subject.engelsk,
            ),
          ];
  });

  test('her name and her absence with its shifts', () async {
    final cubit = build()..start();
    await _settle();
    final state = cubit.state;
    expect(state.status, StaffHomeStatus.ready);
    expect(state.name, 'Eva Fjeld');
    final item = state.current.single;
    expect(item.lessonCount, 2);
    expect(item.coveredLessonCount, 0);
    expect(state.recent, isEmpty);
    await cubit.close();
  });

  test(
    'counts a lesson as covered the moment the shift is confirmed',
    () async {
      final cubit = build()..start();
      await _settle();
      data.shifts = [
        testAbsenceShift(status: ShiftStatus.confirmed),
        testAbsenceShift(
          id: 'abs-eva_2026-11-19_laerer_b',
          start: '12:15',
          end: '13:00',
          className: '6A',
        ),
      ];
      data.changed();
      await _settle();
      expect(cubit.state.current.single.coveredLessonCount, 1);
      await cubit.close();
    },
  );

  test(
    'withdrawn and past absences go under recent, old ones are left out',
    () async {
      data.absences = [
        testAbsence(id: 'abs-withdrawn', status: AbsenceStatus.withdrawn),
        testAbsence(
          id: 'abs-monday',
          startsAt: DateTime(2026, 11, 16),
          endsAt: DateTime(2026, 11, 17),
        ),
        testAbsence(
          id: 'abs-october',
          startsAt: DateTime(2026, 10, 1),
          endsAt: DateTime(2026, 10, 2),
        ),
      ];
      final cubit = build()..start();
      await _settle();
      expect(cubit.state.current, isEmpty);
      expect(cubit.state.recent.map((i) => i.absence.id), [
        'abs-withdrawn',
        'abs-monday',
      ]);
      await cubit.close();
    },
  );
}

/// Lets the streams deliver.
Future<void> _settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
