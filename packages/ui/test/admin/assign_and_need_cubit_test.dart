import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// AssignCubit and NewNeedCubit (step 11B).

void main() {
  late FakeAdminActions actions;

  setUp(() => actions = FakeAdminActions());

  group('AssignCubit', () {
    AssignCubit build() => AssignCubit(
      actions: actions,
      shiftId: 'shift-5b',
      substitutes: testSchoolSubstitutes(),
    );

    test('searches on every word of the name', () {
      final cubit = build();
      expect(cubit.matches, hasLength(4));
      cubit.search('so');
      expect(cubit.matches.map((s) => s.data.name), ['Sofie Berg']);
      cubit.search('per lun');
      expect(cubit.matches.map((s) => s.data.name), ['Per Lunde']);
      cubit.search('ingen');
      expect(cubit.matches, isEmpty);
    });

    test('assigns, once', () async {
      final cubit = build();
      final sofie = testSchoolSubstitutes()[2];
      await cubit.assign(sofie);
      expect(cubit.state.status, AssignStatus.assigned);
      expect(cubit.state.assignedName, 'Sofie Berg');
      await cubit.assign(sofie);
      expect(actions.calls, ['assignManually shift-5b sub-sofie']);
    });

    test('a refusal, then another try', () async {
      actions.assignmentRefusal = ManualAssignmentRefusal.timeCollision;
      final cubit = build();
      await cubit.assign(testSchoolSubstitutes()[0]);
      expect(cubit.state.status, AssignStatus.refused);
      expect(cubit.state.refusal, ManualAssignmentRefusal.timeCollision);
      actions.assignmentRefusal = null;
      await cubit.assign(testSchoolSubstitutes()[1]);
      expect(cubit.state.status, AssignStatus.assigned);
    });

    test('a failed call', () async {
      actions.failure = const ActionFailure('unavailable');
      final cubit = build();
      await cubit.assign(testSchoolSubstitutes()[0]);
      expect(cubit.state.status, AssignStatus.failed);
    });
  });

  group('NewNeedCubit', () {
    var keys = 0;
    NewNeedCubit build() => NewNeedCubit(
      actions: actions,
      clock: () => DateTime(2026, 11, 19, 7, 30),
      newKey: () => 'key-${++keys}',
    );

    setUp(() => keys = 0);

    test('starts today, the whole day, with nobody chosen', () {
      final cubit = build();
      expect(cubit.state.date, LocalDate(2026, 11, 19));
      expect(cubit.state.span, NeedSpan.wholeDay);
      expect(cubit.state.complete, isFalse);
      cubit.chooseStaff('staff-5a');
      expect(cubit.state.complete, isTrue);
    });

    test('the whole day: no times, note and comment trimmed', () async {
      final cubit =
          build()
            ..chooseStaff('staff-5a')
            ..setNote('  Opplegget ligger på pulten. ')
            ..setComment(' Kurs i Bergen ');
      await cubit.send();
      expect(actions.lastAbsence!.toMap(), {
        'staffId': 'staff-5a',
        'date': '2026-11-19',
        'lastDate': null,
        'from': null,
        'to': null,
        'substituteNote': 'Opplegget ligger på pulten.',
        'idempotencyKey': 'key-1',
        'comment': 'Kurs i Bergen',
      });
      expect(cubit.state.status, NeedStatus.sent);
    });

    test('hours: from before to', () async {
      final cubit =
          build()
            ..chooseStaff('staff-5a')
            ..chooseSpan(NeedSpan.hours)
            ..chooseFrom(LocalTime(10, 0))
            ..chooseTo(LocalTime(9, 0));
      expect(cubit.state.complete, isFalse);
      cubit.chooseTo(LocalTime(12, 0));
      await cubit.send();
      expect(actions.lastAbsence!.absence.from, LocalTime(10, 0));
      expect(actions.lastAbsence!.absence.to, LocalTime(12, 0));
      expect(actions.lastAbsence!.absence.lastDate, isNull);
    });

    test('several days need a last day after the first', () async {
      final cubit =
          build()
            ..chooseStaff('staff-5a')
            ..chooseSpan(NeedSpan.severalDays);
      expect(cubit.state.complete, isFalse);
      cubit.chooseLastDate(LocalDate(2026, 11, 20));
      expect(cubit.state.complete, isTrue);
      // A first day after it clears it.
      cubit.chooseDate(LocalDate(2026, 11, 23));
      expect(cubit.state.lastDate, isNull);
    });

    test('a refusal makes the next try new; a failure keeps the key', () async {
      actions.receipt = const AbsenceReceipt(
        refusal: AbsenceRefusal.noteSensitive,
        absenceId: null,
        shiftIds: [],
        firstDispatchAt: null,
      );
      final cubit = build()..chooseStaff('staff-5a');
      await cubit.send();
      expect(cubit.state.status, NeedStatus.refused);
      expect(cubit.state.refusal, AbsenceRefusal.noteSensitive);

      actions.failure = const ActionFailure('unavailable');
      await cubit.send();
      expect(cubit.state.status, NeedStatus.failed);
      await cubit.send();
      expect(actions.calls, [
        'createAbsence key-1',
        'createAbsence key-2',
        'createAbsence key-2',
      ]);
    });
  });
}
