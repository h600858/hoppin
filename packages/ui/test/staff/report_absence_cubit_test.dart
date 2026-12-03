import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// ReportAbsenceCubit (step 10B). It is 21:10 local on Wednesday 18 November;
// Eva's Thursday is 08:30 5B matte, 09:15 5B norsk and 12:15 6A engelsk.

void main() {
  late FakeStaffData data;
  late FakeStaffActions actions;
  var keys = 0;

  ReportAbsenceCubit build() => ReportAbsenceCubit(
    data: data,
    actions: actions,
    tenantId: 'fjellvik',
    schoolId: 'bjorkelia',
    staffId: 'staff-5a',
    clock: () => DateTime(2026, 11, 18, 21, 10),
    newKey: () => 'key-${++keys}',
  );

  setUp(() {
    keys = 0;
    actions = FakeStaffActions();
    data = FakeStaffData()..entries = testThursday();
  });

  test('starts on tomorrow, the whole day, with her lessons', () async {
    final cubit = build();
    expect(cubit.state.status, ReportStatus.loading);
    await cubit.start();
    final state = cubit.state;
    expect(state.status, ReportStatus.editing);
    expect(state.date, LocalDate(2026, 11, 19));
    expect(state.lessons.map((e) => e.className), ['5B', '5B', '6A']);
    expect(state.covered, [0, 1, 2]);
    expect(data.timetableReads, 1);
  });

  test('a whole day sends no times', () async {
    final cubit = build();
    await cubit.start();
    cubit.setNote('  Prøve i matte. Opplegget ligger på pulten.  ');
    await cubit.send();
    final request = actions.lastRequest!;
    expect(request.toMap(), {
      'date': '2026-11-19',
      'lastDate': null,
      'from': null,
      'to': null,
      'substituteNote': 'Prøve i matte. Opplegget ligger på pulten.',
      'idempotencyKey': 'key-1',
    });
    expect(cubit.state.status, ReportStatus.sent);
    expect(cubit.state.receipt!.absenceId, 'abs-eva');
  });

  test('part of the day: from the first lesson tapped to the last', () async {
    final cubit = build();
    await cubit.start();
    cubit.chooseSpan(SpanChoice.partOfDay);
    expect(cubit.state.complete, isFalse);
    cubit
      ..toggleLesson(2)
      ..toggleLesson(0);
    // The lesson in between is included.
    expect(cubit.state.covered, [0, 1, 2]);
    cubit.toggleLesson(0);
    expect(cubit.state.covered, [2]);
    await cubit.send();
    final request = actions.lastRequest!;
    expect(request.from, LocalTime(12, 15));
    expect(request.to, LocalTime(13, 0));
    expect(request.lastDate, isNull);
  });

  test('several days need the last day', () async {
    final cubit = build();
    await cubit.start();
    cubit.chooseSpan(SpanChoice.severalDays);
    expect(cubit.state.complete, isFalse);
    await cubit.send();
    expect(actions.calls, isEmpty);

    cubit.pickLastDate(LocalDate(2026, 11, 20));
    expect(cubit.state.days, 2);
    await cubit.send();
    expect(actions.lastRequest!.lastDate, LocalDate(2026, 11, 20));
    expect(actions.lastRequest!.from, isNull);
  });

  test('today and another date show that day\'s lessons', () async {
    final cubit = build();
    await cubit.start();
    cubit.chooseDay(DayChoice.today);
    // Wednesday: no lessons in the test timetable.
    expect(cubit.state.date, LocalDate(2026, 11, 18));
    expect(cubit.state.lessons, isEmpty);
    cubit.chooseDay(DayChoice.date, date: LocalDate(2026, 11, 26));
    expect(cubit.state.lessons, hasLength(3));
  });

  test('a failed send keeps the key; a change makes a new one', () async {
    actions.failure = const ActionFailure('unavailable');
    final cubit = build();
    await cubit.start();
    await cubit.send();
    expect(cubit.state.status, ReportStatus.failed);
    actions.failure = null;
    await cubit.send();
    expect(actions.calls, ['reportAbsence key-1', 'reportAbsence key-1']);

    // Sent: nothing more can change, and nothing is sent twice.
    await cubit.send();
    expect(actions.calls, hasLength(2));
  });

  test('a refusal shows, and the next try has a new key', () async {
    actions.receipt = const AbsenceReceipt(
      refusal: AbsenceRefusal.noteSensitive,
      absenceId: null,
      shiftIds: [],
      firstDispatchAt: null,
    );
    final cubit = build();
    await cubit.start();
    cubit.setNote('Er hos legen');
    await cubit.send();
    expect(cubit.state.status, ReportStatus.refused);
    expect(cubit.state.refusal, AbsenceRefusal.noteSensitive);
    await cubit.send();
    expect(actions.calls, ['reportAbsence key-1', 'reportAbsence key-2']);
  });

  test('without the timetable she can still report a whole day', () async {
    data.entries = [];
    final cubit = build();
    await cubit.start();
    expect(cubit.state.lessons, isEmpty);
    expect(cubit.state.complete, isTrue);
  });
}
