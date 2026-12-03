import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/main.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// The mobile app with fakes. It is 06:40 on Thursday 19 November, and Kari
// has an open offer for 5A that closes 07:00.

void main() {
  late FakeSubstituteData data;
  late FakeSubstituteActions actions;
  late FakeStaffData staffData;
  late FakeStaffActions staffActions;

  setUp(() {
    actions = FakeSubstituteActions();
    staffActions = FakeStaffActions();
    staffData =
        FakeStaffData()
          ..profile = testStaff()
          ..entries = testThursday()
          ..absences = [testAbsence()]
          ..shifts = [testAbsenceShift()];
    data =
        FakeSubstituteData()
          ..offers = [testOffer('s1')]
          ..shifts = {'s1': Doc('s1', testShift())}
          ..schools = {'bjorkelia': testSchool()}
          ..profile = testSubstitute();
  });

  /// A tall phone, so every button on the offer is on screen.
  void tallPhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  MobileApp app({Session? session, PushService? push}) => MobileApp(
    authService: FakeAuthService(session: session),
    substituteData: data,
    substituteActions: actions,
    staffData: staffData,
    staffActions: staffActions,
    pushFor: push == null ? null : (_) => push,
    clock: () => DateTime.utc(2026, 11, 19, 5, 40),
  );

  group('mobileRedirect', () {
    test('sends substitutes to /vikar and staff to /ansatt', () {
      expect(
        mobileRedirect(SignedIn(substituteSession()), '/logg-inn'),
        '/vikar',
      );
      expect(mobileRedirect(SignedIn(staffSession()), '/logg-inn'), '/ansatt');
      expect(
        mobileRedirect(SignedIn(staffSession(admin: true)), '/vikar'),
        '/ansatt',
      );
    });

    test('lets a substitute move around under /vikar', () {
      final kari = SignedIn(substituteSession());
      expect(mobileRedirect(kari, '/vikar'), isNull);
      expect(mobileRedirect(kari, '/vikar/tilbud/s1_sub-kari'), isNull);
      expect(mobileRedirect(kari, '/vikar/profil'), isNull);
      expect(mobileRedirect(kari, '/vikarer'), '/vikar');
    });

    test('sends everyone else to the login, and stays when already there', () {
      expect(mobileRedirect(const SignedOut(), '/vikar'), '/logg-inn');
      expect(mobileRedirect(const SignedOut(), '/vikar/tilbud/x'), '/logg-inn');
      expect(
        mobileRedirect(const NotLinked(LinkRefusal.notRegistered), '/ansatt'),
        '/logg-inn',
      );
      expect(mobileRedirect(const SignedOut(), '/logg-inn'), isNull);
    });
  });

  test('offerLocation and answerOf agree', () {
    expect(
      offerLocation('s1_sub-kari', PushAction.open),
      '/vikar/tilbud/s1_sub-kari',
    );
    expect(offerLocation('o1', PushAction.yes), '/vikar/tilbud/o1?svar=ja');
    expect(offerLocation('o1', PushAction.no), '/vikar/tilbud/o1?svar=nei');
    expect(answerOf('ja'), PushAnswer.yes);
    expect(answerOf('nei'), PushAnswer.no);
    expect(answerOf(null), isNull);
  });

  testWidgets('starts on the login when nobody is logged in', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Logg inn med telefonnummeret ditt'), findsOneWidget);
  });

  testWidgets('goes straight to Dagen min for a linked substitute', (
    tester,
  ) async {
    await tester.pumpWidget(app(session: substituteSession()));
    await tester.pumpAndSettle();
    expect(find.text(SubstituteTexts.dayTitle), findsOneWidget);
    expect(find.text('Ledig nå'), findsOneWidget);
    expect(find.text(SubstituteTexts.navShifts), findsOneWidget);
  });

  testWidgets('logs in a substitute, and out again from Profil', (
    tester,
  ) async {
    tallPhone(tester);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '00000101');
    await tester.tap(find.text('Send kode'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Logg inn'));
    await tester.pumpAndSettle();
    expect(find.text(SubstituteTexts.dayTitle), findsOneWidget);

    await tester.tap(find.text(SubstituteTexts.navProfile));
    await tester.pumpAndSettle();
    await tester.tap(find.text(SubstituteTexts.signOut));
    await tester.pumpAndSettle();
    expect(find.text('Logg inn med telefonnummeret ditt'), findsOneWidget);
  });

  testWidgets('opens the offer from Dagen min, answers yes, and goes back', (
    tester,
  ) async {
    tallPhone(tester);
    await tester.pumpWidget(app(session: substituteSession()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('day-item-s1')));
    await tester.pumpAndSettle();
    expect(find.text(SubstituteTexts.canYou), findsOneWidget);
    expect(actions.calls, ['markOpened s1_sub-kari']);
    // Full screen: no bottom navigation over the offer.
    expect(find.text(SubstituteTexts.navShifts), findsNothing);

    await tester.tap(find.text(SubstituteTexts.yes));
    await tester.pumpAndSettle();
    expect(find.text(SubstituteTexts.yours), findsOneWidget);

    await tester.tap(find.text(SubstituteTexts.close).last);
    await tester.pumpAndSettle();
    expect(find.text(SubstituteTexts.dayTitle), findsOneWidget);
  });

  group('push (step 9B)', () {
    testWidgets('starts for a substitute, and a tap opens the offer', (
      tester,
    ) async {
      tallPhone(tester);
      final push = FakePushService();
      await tester.pumpWidget(app(session: substituteSession(), push: push));
      await tester.pumpAndSettle();
      expect(push.started, isTrue);

      push.tap('s1_sub-kari');
      await tester.pumpAndSettle();
      expect(find.text(SubstituteTexts.canYou), findsOneWidget);
      // Opened, so no SMS follows.
      expect(actions.calls, ['markOpened s1_sub-kari']);
    });

    testWidgets('«Ja» in the push opens the offer and takes it', (
      tester,
    ) async {
      tallPhone(tester);
      final push = FakePushService();
      await tester.pumpWidget(app(session: substituteSession(), push: push));
      await tester.pumpAndSettle();

      push.tap('s1_sub-kari', PushAction.yes);
      await tester.pumpAndSettle();
      expect(actions.calls.first, 'markOpened s1_sub-kari');
      expect(actions.calls.last, startsWith('claim s1_sub-kari '));
      expect(find.text(SubstituteTexts.yours), findsOneWidget);
    });

    testWidgets('«Kan ikke» in the push opens the offer and declines', (
      tester,
    ) async {
      tallPhone(tester);
      final push = FakePushService();
      await tester.pumpWidget(app(session: substituteSession(), push: push));
      await tester.pumpAndSettle();

      push.tap('s1_sub-kari', PushAction.no);
      await tester.pumpAndSettle();
      expect(actions.calls.last, 'decline s1_sub-kari kan_ikke');
      expect(find.text(SubstituteTexts.declined), findsOneWidget);
    });

    testWidgets('«Ja» after someone else was first sends nothing', (
      tester,
    ) async {
      data.shifts = {
        's1': Doc(
          's1',
          testShift(
            status: ShiftStatus.claimed,
            assignedSubstituteId: 'sub-ola',
          ),
        ),
      };
      tallPhone(tester);
      final push = FakePushService();
      await tester.pumpWidget(app(session: substituteSession(), push: push));
      await tester.pumpAndSettle();

      push.tap('s1_sub-kari', PushAction.yes);
      await tester.pumpAndSettle();
      expect(actions.calls, ['markOpened s1_sub-kari']);
      expect(find.text(SubstituteTexts.taken), findsOneWidget);
    });

    testWidgets('stops when she logs out', (tester) async {
      tallPhone(tester);
      final push = FakePushService();
      await tester.pumpWidget(app(session: substituteSession(), push: push));
      await tester.pumpAndSettle();
      await tester.tap(find.text(SubstituteTexts.navProfile));
      await tester.pumpAndSettle();
      await tester.tap(find.text(SubstituteTexts.signOut));
      await tester.pumpAndSettle();
      expect(push.started, isFalse);
    });
  });

  group('Mine oppdrag and Profil (step 9B2)', () {
    Future<void> openProfile(WidgetTester tester) async {
      tallPhone(tester);
      await tester.pumpWidget(app(session: substituteSession()));
      await tester.pumpAndSettle();
      await tester.tap(find.text(SubstituteTexts.navProfile));
      await tester.pumpAndSettle();
      expect(find.text('Kari Nes'), findsOneWidget);
    }

    testWidgets('Mine oppdrag is the middle tab', (tester) async {
      tallPhone(tester);
      await tester.pumpWidget(app(session: substituteSession()));
      await tester.pumpAndSettle();
      await tester.tap(find.text(SubstituteTexts.navShifts));
      await tester.pumpAndSettle();
      expect(find.text(SubstituteTexts.tabUpcoming), findsOneWidget);
      expect(find.text(SubstituteTexts.noUpcoming), findsOneWidget);
      expect(find.text('Du har sagt maks 3 dager i uka.'), findsOneWidget);
    });

    testWidgets('Endre opens the preferences, and Lagre goes back', (
      tester,
    ) async {
      await openProfile(tester);
      await tester.tap(find.text(SubstituteTexts.edit));
      await tester.pumpAndSettle();
      expect(find.text(SubstituteTexts.preferencesTitle), findsOneWidget);
      await tester.tap(find.byKey(const Key('weekday-3')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(SubstituteTexts.save));
      await tester.pumpAndSettle();
      expect(actions.calls, ['updatePreferences']);
      expect(find.text(SubstituteTexts.profileTitle), findsOneWidget);
    });

    testWidgets('Sett meg utilgjengelig saves, and Lukk goes back', (
      tester,
    ) async {
      await openProfile(tester);
      await tester.tap(find.text(SubstituteTexts.setUnavailable));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(FilledButton, SubstituteTexts.setUnavailable),
      );
      await tester.pumpAndSettle();
      expect(actions.calls.single, startsWith('setUnavailable'));
      await tester.tap(
        find.widgetWithText(FilledButton, SubstituteTexts.close),
      );
      await tester.pumpAndSettle();
      expect(find.text(SubstituteTexts.profileTitle), findsOneWidget);
    });

    testWidgets('Se alt som er lagret om meg shows my data', (tester) async {
      actions.myDataResult = testMyData();
      await openProfile(tester);
      await tester.tap(find.text(SubstituteTexts.seeAll));
      await tester.pumpAndSettle();
      expect(find.text(SubstituteTexts.myDataTitle), findsOneWidget);
      expect(actions.calls, ['myData']);
    });
  });

  group('staff (step 10B)', () {
    testWidgets('land on Mine fravær', (tester) async {
      tallPhone(tester);
      await tester.pumpWidget(app(session: staffSession()));
      await tester.pumpAndSettle();
      expect(find.text(StaffTexts.homeTitle), findsOneWidget);
      expect(find.text('Hei, Eva'), findsOneWidget);
      expect(find.text('0 av 1 time dekket'), findsOneWidget);
      // No bottom navigation for staff.
      expect(find.text(SubstituteTexts.navShifts), findsNothing);
    });

    testWidgets('report, see the receipt, and Ferdig goes back', (
      tester,
    ) async {
      tallPhone(tester);
      await tester.pumpWidget(app(session: staffSession()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('report')));
      await tester.pumpAndSettle();
      expect(find.text(StaffTexts.noteWarning), findsOneWidget);

      await tester.tap(find.byKey(const Key('send')));
      await tester.pumpAndSettle();
      expect(staffActions.calls.single, startsWith('reportAbsence '));
      expect(find.text(StaffTexts.receiptTitle), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, StaffTexts.done));
      await tester.pumpAndSettle();
      expect(find.text(StaffTexts.homeTitle), findsOneWidget);
    });

    testWidgets('open an absence from the list', (tester) async {
      tallPhone(tester);
      await tester.pumpWidget(app(session: staffSession()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('absence-abs-eva')));
      await tester.pumpAndSettle();
      expect(find.text(StaffTexts.absenceTitle), findsOneWidget);
      expect(find.text('VENTER'), findsOneWidget);
    });

    testWidgets('push starts, and «dekket» opens Mine fravær', (tester) async {
      tallPhone(tester);
      final push = FakePushService();
      await tester.pumpWidget(app(session: staffSession(), push: push));
      await tester.pumpAndSettle();
      expect(push.started, isTrue);

      await tester.tap(find.byKey(const Key('absence-abs-eva')));
      await tester.pumpAndSettle();
      push.tapCovered();
      await tester.pumpAndSettle();
      expect(find.text(StaffTexts.homeTitle), findsOneWidget);
    });

    testWidgets('log out from the menu', (tester) async {
      tallPhone(tester);
      await tester.pumpWidget(app(session: staffSession()));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(StaffTexts.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.text(StaffTexts.signOut));
      await tester.pumpAndSettle();
      expect(find.text('Logg inn med telefonnummeret ditt'), findsOneWidget);
    });
  });

  test('absenceLocation carries the first dispatch time', () {
    expect(absenceLocation('abs-1'), '/ansatt/fravaer/abs-1');
    expect(
      absenceLocation(
        'abs-1',
        firstDispatchAt: DateTime.utc(2026, 11, 19, 5, 30),
      ),
      '/ansatt/fravaer/abs-1?forste=2026-11-19T05%3A30%3A00.000Z',
    );
  });
}
