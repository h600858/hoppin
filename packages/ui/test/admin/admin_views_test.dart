import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// The admin web screens (step 11B) with fakes, on a wide screen. BlocProvider
// makes the cubits and closes them when the test takes the screen down;
// awaiting close() in a widget test hangs (step 9B1).

void main() {
  late FakeAdminData data;
  late FakeAdminActions actions;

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
          ]
          ..offers = [
            testSentOffer('shift-5b', 'sub-kari', wave: 2, sentAt: '07:22'),
            testSentOffer('shift-7b', 'sub-kari', status: OfferStatus.expired),
          ]
          ..escalations = [testEscalation()]
          ..tasks = [testTask('t-long')];
  });

  void widePage(WidgetTester tester) {
    tester.view.physicalSize = const Size(1440, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  OverviewCubit overview() => OverviewCubit(
    data: data,
    actions: actions,
    tenantId: 'fjellvik',
    schoolId: 'bjorkelia',
    staffId: 'staff-rektor',
    clock: () => DateTime(2026, 11, 19, 7, 30),
    ticks: const Stream.empty(),
  );

  group('OverviewView', () {
    Future<List<String>> pump(WidgetTester tester) async {
      widePage(tester);
      final opened = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: innhoppTheme(),
          home: Scaffold(
            body: BlocProvider(
              create: (_) => overview()..start(),
              child: OverviewView(
                actions: actions,
                onOpenEscalation: opened.add,
                clock: () => DateTime(2026, 11, 19, 7, 30),
                newKey: () => 'need-key-1',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return opened;
    }

    testWidgets('the day: title, numbers, rows and who is away', (
      tester,
    ) async {
      final opened = await pump(tester);
      expect(find.text('Torsdag 19. november'), findsOneWidget);
      expect(
        find.byKey(const Key('count-${AdminTexts.countToday}')),
        findsOneWidget,
      );
      expect(find.text('5B · Matematikk'), findsOneWidget);
      expect(find.text('Eva Fjeld · meldt 06:52'), findsNWidgets(3));
      expect(
        find.text('Bølge 2 · 1 spurt · svar innen 22 min'),
        findsOneWidget,
      );
      expect(
        find.text('1 spurt, ingen ja. Frist gikk ut 07:22'),
        findsOneWidget,
      );
      expect(find.text('Per Lunde · bekreftet 06:49'), findsOneWidget);
      expect(find.text('ESKALERT'), findsOneWidget);
      expect(find.textContaining('Et fravær er over 14 dager'), findsOneWidget);

      await tester.tap(find.byKey(const Key('solve-shift-7b')));
      expect(opened, ['shift-7b_2']);
    });

    testWidgets('assign from the table: search, pick, done', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('assign-shift-5b')));
      await tester.pumpAndSettle();
      expect(find.text(AdminTexts.assignTitle), findsWidgets);
      await tester.enterText(find.byKey(const Key('search')), 'sofie');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('candidate-sub-kari')), findsNothing);
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('candidate-sub-sofie')),
          matching: find.text(AdminTexts.assignButton),
        ),
      );
      await tester.pumpAndSettle();
      expect(actions.calls, ['assignManually shift-5b sub-sofie']);
      expect(find.text(AdminTexts.assigned('Sofie Berg')), findsOneWidget);
    });

    testWidgets('assign says why not', (tester) async {
      actions.assignmentRefusal = ManualAssignmentRefusal.claimed;
      await pump(tester);
      await tester.tap(find.byKey(const Key('assign-shift-5b')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('candidate-sub-kari')),
          matching: find.text(AdminTexts.assignButton),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          AdminTexts.assignmentRefusal(ManualAssignmentRefusal.claimed),
        ),
        findsOneWidget,
      );
    });

    testWidgets('pause needs a reason', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('dispatch')));
      await tester.pumpAndSettle();
      expect(find.text(AdminTexts.pauseTitle), findsOneWidget);
      final confirm = find.byKey(const Key('confirm-dispatch'));
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      await tester.enterText(
        find.byKey(const Key('reason')),
        'Planleggingsdag',
      );
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(actions.calls, ['updateSchoolConfig 3']);
      expect(actions.lastConfigChange!.settings.dispatchEnabled, isFalse);
      expect(find.text(AdminTexts.pauseTitle), findsNothing);
    });

    testWidgets('paused: the banner, and the button turns it on', (
      tester,
    ) async {
      data.config = testSchoolConfig(dispatchEnabled: false);
      await pump(tester);
      expect(find.text(AdminTexts.paused), findsOneWidget);
      expect(find.text(AdminTexts.resume), findsOneWidget);
    });

    testWidgets('a new need for Eva, the whole day', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('new-need')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('staff')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eva Fjeld').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('need-comment')),
        'Kurs i Bergen',
      );
      await tester.tap(find.byKey(const Key('create-need')));
      await tester.pumpAndSettle();
      expect(actions.calls, ['createAbsence need-key-1']);
      expect(actions.lastAbsence!.staffId, 'staff-5a');
      expect(actions.lastAbsence!.comment, 'Kurs i Bergen');
      expect(find.text(AdminTexts.needCreated(1)), findsOneWidget);
    });

    testWidgets('closes a task in the inbox', (tester) async {
      await pump(tester);
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('task-t-long')),
          matching: find.text(AdminTexts.closeTask),
        ),
      );
      await tester.pumpAndSettle();
      expect(actions.calls, ['closeAdminTask t-long']);
    });
  });

  group('EscalationView', () {
    Future<void> pump(WidgetTester tester) async {
      widePage(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: innhoppTheme(),
          home: Scaffold(
            body: BlocProvider(
              create:
                  (_) => EscalationCubit(
                    data: data,
                    actions: actions,
                    tenantId: 'fjellvik',
                    schoolId: 'bjorkelia',
                    escalationId: 'shift-7b_2',
                    clock: () => DateTime(2026, 11, 19, 7, 30),
                    ticks: const Stream.empty(),
                  )..start(),
              child: EscalationView(onBack: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the package: candidates, free staff, who was asked', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Frist gikk ut 07:22 · 8 min siden'), findsOneWidget);
      expect(find.text('7B · Matematikk'), findsOneWidget);
      expect(find.text('Sofie Berg'), findsOneWidget);
      expect(
        find.text(
          'Har hatt 7B ni ganger i vår, men svarer sjelden før kl. 08.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Lise Tveit har ingen undervisning i hele tidsrommet.'),
        findsOneWidget,
      );
      expect(find.text('2 bølger · 3 personer'), findsOneWidget);
      expect(find.text('NEI'), findsOneWidget);
      expect(find.text('INGEN SVAR'), findsNWidgets(2));
    });

    testWidgets('assigns Sofie after asking', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('assign-sub-sofie')));
      await tester.pumpAndSettle();
      expect(find.text(AdminTexts.confirmAssign('Sofie Berg')), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm-assign')));
      await tester.pumpAndSettle();
      expect(actions.calls, ['assignManually shift-7b sub-sofie']);
    });

    testWidgets('solved inside the school, with how', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('resolve')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('solution-mergedGroups')));
      await tester.pumpAndSettle();
      expect(actions.calls, ['resolveEscalation shift-7b merged_groups']);
    });

    testWidgets('a wider wave, and the refusal when it was too late', (
      tester,
    ) async {
      actions.newWaveSent = false;
      await pump(tester);
      await tester.tap(find.byKey(const Key('new-wave')));
      await tester.pumpAndSettle();
      expect(actions.calls, ['sendNewWave shift-7b']);
      expect(find.text(AdminTexts.notEscalatedAnymore), findsOneWidget);
    });
  });
}
