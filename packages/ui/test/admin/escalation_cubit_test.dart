import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// EscalationCubit (step 11B): the package for 7B, live, and its three
// actions.

void main() {
  late FakeAdminData data;
  late FakeAdminActions actions;

  EscalationCubit build({String id = 'shift-7b_2'}) => EscalationCubit(
    data: data,
    actions: actions,
    tenantId: 'fjellvik',
    schoolId: 'bjorkelia',
    escalationId: id,
    clock: () => DateTime(2026, 11, 19, 7, 30),
    ticks: const Stream.empty(),
  );

  setUp(() {
    actions = FakeAdminActions();
    data =
        FakeAdminData()
          ..staff = testSchoolStaff()
          ..substitutes = testSchoolSubstitutes()
          ..shifts = [testDayShift('shift-7b', status: ShiftStatus.escalated)]
          ..escalations = [testEscalation()];
  });

  test('the escalation, its shift and the names', () async {
    final cubit = build()..start();
    await _settle();
    final state = cubit.state as EscalationReady;
    expect(state.shift?.status, ShiftStatus.escalated);
    expect(state.substituteNames['sub-sofie'], 'Sofie Berg');
    expect(state.staffNames['staff-lise'], 'Lise Tveit');
    expect(state.resolved, isFalse);
    await cubit.close();
  });

  test('not found, also for another school', () async {
    final cubit = build(id: 'nothing')..start();
    await _settle();
    expect(cubit.state, isA<EscalationNotFound>());
    await cubit.close();

    data.escalations = [testEscalation(id: 'other_1', schoolId: 'nordli')];
    final other = build(id: 'other_1')..start();
    await _settle();
    expect(other.state, isA<EscalationNotFound>());
    await other.close();
  });

  test('assigns the first candidate', () async {
    final cubit = build()..start();
    await _settle();
    await cubit.assign('sub-sofie');
    expect(actions.calls, ['assignManually shift-7b sub-sofie']);
    expect((cubit.state as EscalationReady).notice, isNull);
    await cubit.close();
  });

  test('says why when the server will not', () async {
    actions.assignmentRefusal = ManualAssignmentRefusal.policeCertificate;
    final cubit = build()..start();
    await _settle();
    await cubit.assign('sub-sofie');
    final notice = (cubit.state as EscalationReady).notice;
    expect(notice, isA<AssignmentRefused>());
    expect(
      (notice! as AssignmentRefused).refusal,
      ManualAssignmentRefusal.policeCertificate,
    );
    await cubit.close();
  });

  test('a wider wave, and solved inside the school', () async {
    final cubit = build()..start();
    await _settle();
    await cubit.sendNewWave();
    await cubit.resolve(InternalSolution.mergedGroups);
    expect(actions.calls, [
      'sendNewWave shift-7b',
      'resolveEscalation shift-7b merged_groups',
    ]);
    await cubit.close();
  });

  test('someone else was first', () async {
    actions.newWaveSent = false;
    final cubit = build()..start();
    await _settle();
    await cubit.sendNewWave();
    expect((cubit.state as EscalationReady).notice, isA<NoLongerEscalated>());
    await cubit.close();
  });

  test('a failed call says so, and frees the buttons', () async {
    actions.failure = const ActionFailure('unavailable');
    final cubit = build()..start();
    await _settle();
    await cubit.resolve(InternalSolution.internalStaff);
    final state = cubit.state as EscalationReady;
    expect(state.notice, isA<EscalationActionFailed>());
    expect(state.busy, isFalse);
    await cubit.close();
  });

  test('once resolved, nothing more is sent', () async {
    data.escalations = [
      testEscalation(
        resolvedAt: DateTime(2026, 11, 19, 7, 35),
        resolution: EscalationResolution.manualAssignment,
      ),
    ];
    final cubit = build()..start();
    await _settle();
    expect((cubit.state as EscalationReady).resolved, isTrue);
    await cubit.assign('sub-sofie');
    expect(actions.calls, isEmpty);
    await cubit.close();
  });
}

/// Lets the streams deliver.
Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
