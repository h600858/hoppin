import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// OverviewCubit (step 11B). Thursday 19 November at Bjørkelia, 07:30 local:
// 7B escalated, 5B in its second wave, 6A covered in the app, 3C given by
// the principal, and one shift no longer needed.

void main() {
  late FakeAdminData data;
  late FakeAdminActions actions;

  OverviewCubit build() => OverviewCubit(
    data: data,
    actions: actions,
    tenantId: 'fjellvik',
    schoolId: 'bjorkelia',
    staffId: 'staff-rektor',
    clock: () => DateTime(2026, 11, 19, 7, 30),
    ticks: const Stream.empty(),
  );

  setUp(() {
    actions = FakeAdminActions();
    data =
        FakeAdminData()
          ..school = testSchool()
          ..config = testSchoolConfig()
          ..staff = testSchoolStaff()
          ..substitutes = testSchoolSubstitutes()
          ..absences = {'abs-eva': testDayAbsence()}
          ..shifts = [
            testDayShift('shift-7b', status: ShiftStatus.escalated),
            testDayShift(
              'shift-5b',
              end: '09:15',
              className: '5B',
              deadline: '07:52',
            ),
            testDayShift(
              'shift-6a',
              start: '12:15',
              end: '13:00',
              className: '6A',
              subject: Subject.engelsk,
              status: ShiftStatus.confirmed,
              assignedSubstituteId: 'sub-per',
              assignedAt: '06:49',
            ),
            testDayShift(
              'shift-3c',
              start: '11:00',
              end: '11:45',
              className: '3C',
              subject: Subject.kroppsoving,
              status: ShiftStatus.manuallyAssigned,
              assignedSubstituteId: 'sub-kari',
              assignedAt: '07:05',
            ),
            testDayShift(
              'shift-gone',
              start: '13:00',
              end: '14:00',
              className: '4A',
              status: ShiftStatus.withdrawn,
            ),
          ]
          ..offers = [
            testSentOffer('shift-5b', 'sub-kari'),
            testSentOffer(
              'shift-5b',
              'sub-jonas',
              status: OfferStatus.declined,
              respondedAt: '07:10',
            ),
            testSentOffer('shift-5b', 'sub-sofie', wave: 2, sentAt: '07:22'),
            testSentOffer('shift-5b', 'sub-per', wave: 2, sentAt: '07:22'),
            testSentOffer('shift-7b', 'sub-kari', status: OfferStatus.expired),
            testSentOffer('shift-7b', 'sub-per', status: OfferStatus.expired),
          ]
          ..events = {
            'shift-6a': [
              testEvent(
                'shift-6a',
                ShiftStatus.offering,
                ShiftStatus.claimed,
                '06:47',
                actor: ShiftEventActor.substitute,
                actorId: 'sub-per',
              ),
              testEvent(
                'shift-6a',
                ShiftStatus.claimed,
                ShiftStatus.confirmed,
                '06:49',
              ),
            ],
            'shift-7b': [
              testEvent(
                'shift-7b',
                ShiftStatus.offering,
                ShiftStatus.escalated,
                '07:22',
              ),
            ],
          }
          ..escalations = [testEscalation()]
          ..tasks = [
            testTask('t-long'),
            testTask(
              't-esc',
              kind: AdminTaskKind.escalation,
              escalationId: 'shift-7b_2',
            ),
          ];
  });

  test('the day: rows by start, who is away, and what went out', () async {
    final cubit = build()..start();
    await _settle();
    final state = cubit.state;
    expect(state.status, OverviewStatus.ready);
    expect(state.schoolName, 'Bjørkelia skole');
    expect(state.adminName, 'Rita Rektorsen');
    expect(state.rows.map((r) => r.shift.id), [
      'shift-5b',
      'shift-7b',
      'shift-3c',
      'shift-6a',
      'shift-gone',
    ]);

    final fiveB = state.rows.first;
    expect(fiveB.awayName, 'Eva Fjeld');
    expect(fiveB.reportedAt, DateTime(2026, 11, 19, 6, 52));
    expect(fiveB.wave, 2);
    expect(fiveB.asked, 2);
    expect(fiveB.canAssign, isTrue);

    final sevenB = state.rows[1];
    expect(sevenB.escalationId, 'shift-7b_2');
    // Escalated: everyone asked, all waves.
    expect(sevenB.asked, 2);
    expect(sevenB.canAssign, isFalse);

    expect(state.rows[3].substituteName, 'Per Lunde');
    await cubit.close();
  });

  test('the four numbers come from overviewCounts', () async {
    final cubit = build()..start();
    await _settle();
    expect(
      cubit.state.counts,
      const OverviewCounts(
        today: 4,
        coveredAutomatically: 1,
        sentOut: 1,
        needsYou: 1,
      ),
    );
    await cubit.close();
  });

  test(
    'the activity feed, newest first, with the no from the offers',
    () async {
      final cubit = build()..start();
      await _settle();
      expect(cubit.state.activity.map((a) => a.text), [
        '7B · Matematikk eskalert til deg. Ingen svarte ja innen fristen',
        'Jonas Haugen takket nei til 5B · Matematikk',
        'Per Lunde har 6A · Engelsk',
        'Per Lunde takket ja til 6A · Engelsk',
      ]);
      expect(cubit.state.lastChange, DateTime(2026, 11, 19, 7, 22));
      await cubit.close();
    },
  );

  test('filters: open and covered', () async {
    final cubit = build()..start();
    await _settle();
    cubit.setFilter(ShiftFilter.open);
    expect(cubit.state.shown.map((r) => r.shift.id), ['shift-5b', 'shift-7b']);
    cubit.setFilter(ShiftFilter.covered);
    expect(cubit.state.shown.map((r) => r.shift.id), ['shift-3c', 'shift-6a']);
    await cubit.close();
  });

  test('the inbox leaves escalations to their own screen', () async {
    final cubit = build()..start();
    await _settle();
    expect(cubit.state.tasks.map((t) => t.id), ['t-long']);
    expect(cubit.state.escalations.single.shift?.absenceId, 'abs-eva');
    await cubit.close();
  });

  test('changes arrive live', () async {
    final cubit = build()..start();
    await _settle();
    data.shifts = [
      for (final s in data.shifts)
        s.id == 'shift-5b'
            ? testDayShift(
              'shift-5b',
              end: '09:15',
              className: '5B',
              status: ShiftStatus.confirmed,
              assignedSubstituteId: 'sub-sofie',
              assignedAt: '07:31',
            )
            : s,
    ];
    data.changed();
    await _settle();
    expect(cubit.state.rows.first.substituteName, 'Sofie Berg');
    expect(cubit.state.counts.sentOut, 0);
    await cubit.close();
  });

  test('another day', () async {
    final cubit = build()..start();
    await _settle();
    cubit.nextDay();
    await _settle();
    expect(data.days, [LocalDate(2026, 11, 19), LocalDate(2026, 11, 20)]);
    expect(cubit.state.day, LocalDate(2026, 11, 20));
    expect(cubit.state.rows, isEmpty);
    cubit.showToday();
    await _settle();
    expect(cubit.state.rows, hasLength(5));
    await cubit.close();
  });

  test('pause: the switches as they are, with dispatch off', () async {
    final cubit = build()..start();
    await _settle();
    expect(
      await cubit.setDispatch(enabled: false, reason: 'Planleggingsdag'),
      isNull,
    );
    final change = actions.lastConfigChange!;
    expect(change.expectedVersion, 3);
    expect(change.reason, 'Planleggingsdag');
    expect(change.settings.dispatchEnabled, isFalse);
    expect(change.settings.alreadyAsked, isTrue);
    await cubit.close();
  });

  test('closes a task', () async {
    final cubit = build()..start();
    await _settle();
    expect(await cubit.closeTask('t-long'), isTrue);
    expect(actions.calls, ['closeAdminTask t-long']);
    await cubit.close();
  });

  test('fails, and starts again', () async {
    data.shiftsError = Exception('nett');
    final cubit = build()..start();
    await _settle();
    expect(cubit.state.status, OverviewStatus.failed);
    data.shiftsError = null;
    await cubit.retry();
    await _settle();
    expect(cubit.state.status, OverviewStatus.ready);
    await cubit.close();
  });
}

/// Lets the streams deliver.
Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
