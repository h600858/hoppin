import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// The staff screens (step 10B) with fakes. BlocProvider makes the cubits and
// closes them when the test takes the screen down; awaiting close() in a
// widget test hangs (step 9B1).

void main() {
  late FakeStaffData data;
  late FakeStaffActions actions;

  setUp(() {
    actions = FakeStaffActions();
    data =
        FakeStaffData()
          ..profile = testStaff()
          ..entries = testThursday()
          ..absences = [testAbsence()]
          ..shifts = [
            testAbsenceShift(status: ShiftStatus.confirmed),
            testAbsenceShift(
              id: 'abs-eva_2026-11-19_laerer_b',
              start: '12:15',
              end: '13:00',
              className: '6A',
              subject: Subject.engelsk,
            ),
          ];
  });

  void tallPhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> pumpApp(WidgetTester tester, Widget child) async {
    tallPhone(tester);
    await tester.pumpWidget(MaterialApp(theme: innhoppTheme(), home: child));
    await tester.pumpAndSettle();
  }

  group('StaffHomeView', () {
    testWidgets('greets her, shows the absence and opens it', (tester) async {
      final opened = <String>[];
      var reports = 0;
      await pumpApp(
        tester,
        BlocProvider(
          create:
              (_) => StaffHomeCubit(
                data: data,
                staffId: 'staff-5a',
                clock: () => DateTime(2026, 11, 19, 6, 40),
              )..start(),
          child: StaffHomeView(
            onReport: () => reports++,
            onOpenAbsence: opened.add,
          ),
        ),
      );
      expect(find.text('Hei, Eva'), findsOneWidget);
      expect(find.text(StaffTexts.homeTitle), findsOneWidget);
      expect(find.text('Tor 19. nov'), findsOneWidget);
      expect(find.text('1 av 2 timer dekket'), findsOneWidget);

      await tester.tap(find.byKey(const Key('absence-abs-eva')));
      await tester.tap(find.byKey(const Key('report')));
      expect(opened, ['abs-eva']);
      expect(reports, 1);
    });

    testWidgets('says so when nothing is reported', (tester) async {
      data.absences = [];
      await pumpApp(
        tester,
        BlocProvider(
          create:
              (_) => StaffHomeCubit(
                data: data,
                staffId: 'staff-5a',
                clock: () => DateTime(2026, 11, 19, 6, 40),
              )..start(),
          child: StaffHomeView(onReport: () {}, onOpenAbsence: (_) {}),
        ),
      );
      expect(find.text(StaffTexts.nothingReported), findsOneWidget);
    });
  });

  group('ReportAbsenceView', () {
    Future<List<AbsenceReceipt>> pump(WidgetTester tester) async {
      final sent = <AbsenceReceipt>[];
      await pumpApp(
        tester,
        BlocProvider(
          create:
              (_) => ReportAbsenceCubit(
                data: data,
                actions: actions,
                tenantId: 'fjellvik',
                schoolId: 'bjorkelia',
                staffId: 'staff-5a',
                clock: () => DateTime(2026, 11, 18, 21, 10),
                newKey: () => 'key-1',
              )..start(),
          child: ReportAbsenceView(onClose: () {}, onSent: sent.add),
        ),
      );
      return sent;
    }

    testWidgets('tomorrow, the whole day, her three lessons', (tester) async {
      final sent = await pump(tester);
      expect(find.text('I morgen'), findsNWidgets(2));
      expect(find.text('5B · Matematikk'), findsOneWidget);
      expect(find.text('6A · Engelsk'), findsOneWidget);
      expect(find.text(StaffTexts.noteWarning), findsOneWidget);
      expect(find.text('Meld fravær for 3 timer'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('note')),
        'Opplegget ligger på pulten.',
      );
      await tester.tap(find.byKey(const Key('send')));
      await tester.pumpAndSettle();
      expect(
        actions.lastRequest!.substituteNote,
        'Opplegget ligger på pulten.',
      );
      expect(sent, hasLength(1));
    });

    testWidgets('part of the day: tap the lessons', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('span-part')));
      await tester.pumpAndSettle();
      expect(find.text(StaffTexts.tapLessons), findsOneWidget);
      await tester.tap(find.byKey(const Key('lesson-2')));
      await tester.pumpAndSettle();
      expect(find.text('Meld fravær for 1 time'), findsOneWidget);
    });

    testWidgets('shows the refusal for a note that says why', (tester) async {
      actions.receipt = const AbsenceReceipt(
        refusal: AbsenceRefusal.noteSensitive,
        absenceId: null,
        shiftIds: [],
        firstDispatchAt: null,
      );
      final sent = await pump(tester);
      await tester.tap(find.byKey(const Key('send')));
      await tester.pumpAndSettle();
      expect(
        find.text(StaffTexts.refusal(AbsenceRefusal.noteSensitive)),
        findsOneWidget,
      );
      expect(sent, isEmpty);
    });
  });

  group('AbsenceView', () {
    Future<void> pump(WidgetTester tester, {DateTime? firstDispatchAt}) =>
        pumpApp(
          tester,
          BlocProvider(
            create:
                (_) => AbsenceCubit(
                  data: data,
                  actions: actions,
                  staffId: 'staff-5a',
                  absenceId: 'abs-eva',
                )..start(),
            child: AbsenceView(
              onDone: () {},
              firstDispatchAt: firstDispatchAt,
              now: DateTime(2026, 11, 18, 21, 10),
            ),
          ),
        );

    testWidgets(
      'the receipt: when the first requests go out, and each lesson',
      (tester) async {
        await pump(tester, firstDispatchAt: DateTime(2026, 11, 19, 6, 30));
        expect(find.text(StaffTexts.receiptTitle), findsOneWidget);
        expect(
          find.text(
            'Du trenger ikke gjøre noe mer. Første forespørsel til vikarer går '
            'ut kl. 06:30 i morgen.',
          ),
          findsOneWidget,
        );
        expect(find.text('DEKKET'), findsOneWidget);
        expect(find.text('VENTER'), findsOneWidget);
      },
    );

    testWidgets('withdraws after asking first', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('withdraw')));
      await tester.pumpAndSettle();
      expect(find.text(StaffTexts.withdrawTitle), findsOneWidget);
      await tester.tap(find.text(StaffTexts.confirmWithdraw));
      await tester.pumpAndSettle();
      expect(actions.calls, ['withdrawAbsence abs-eva']);
    });
  });
}
