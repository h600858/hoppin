import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// AbsenceCubit (step 10B): the receipt, live, and withdrawing.

void main() {
  late FakeStaffData data;
  late FakeStaffActions actions;

  AbsenceCubit build({String absenceId = 'abs-eva'}) => AbsenceCubit(
    data: data,
    actions: actions,
    staffId: 'staff-5a',
    absenceId: absenceId,
  );

  setUp(() {
    actions = FakeStaffActions();
    data =
        FakeStaffData()
          ..absences = [testAbsence()]
          ..shifts = [testAbsenceShift()];
  });

  test('shows the absence and its shifts', () async {
    final cubit = build()..start();
    await _settle();
    final state = cubit.state as AbsenceReady;
    expect(state.item.shifts, hasLength(1));
    expect(state.withdrawn, isFalse);
    await cubit.close();
  });

  test('not found for an absence that is not hers', () async {
    final cubit = build(absenceId: 'abs-other')..start();
    await _settle();
    expect(cubit.state, isA<AbsenceNotFound>());
    await cubit.close();
  });

  test('withdraws, and shows it when Firestore has it', () async {
    final cubit = build()..start();
    await _settle();
    await cubit.withdraw();
    expect(actions.calls, ['withdrawAbsence abs-eva']);

    data.absences = [testAbsence(status: AbsenceStatus.withdrawn)];
    data.shifts = [testAbsenceShift(status: ShiftStatus.withdrawn)];
    data.changed();
    await _settle();
    final state = cubit.state as AbsenceReady;
    expect(state.withdrawn, isTrue);
    expect(state.substituteAlreadyHad, isFalse);

    // Once withdrawn, nothing more to withdraw.
    await cubit.withdraw();
    expect(actions.calls, hasLength(1));
    await cubit.close();
  });

  test('withdrawn after a substitute had it: the school tells them', () async {
    data
      ..absences = [testAbsence(status: AbsenceStatus.withdrawn)]
      ..shifts = [testAbsenceShift(status: ShiftStatus.confirmed)];
    final cubit = build()..start();
    await _settle();
    expect((cubit.state as AbsenceReady).substituteAlreadyHad, isTrue);
    await cubit.close();
  });

  test('says when withdrawing did not arrive', () async {
    actions.failure = const ActionFailure('unavailable');
    final cubit = build()..start();
    await _settle();
    await cubit.withdraw();
    final state = cubit.state as AbsenceReady;
    expect(state.withdrawFailed, isTrue);
    expect(state.withdrawing, isFalse);
    await cubit.close();
  });
}

/// Lets the streams deliver.
Future<void> _settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
