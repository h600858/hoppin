import 'package:admin_web/main.dart';
import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

void main() {
  group('adminRedirect', () {
    test(
      'lets admins in, and sends everyone else who is logged in to /ingen-tilgang',
      () {
        final admin = SignedIn(staffSession(admin: true));
        expect(adminRedirect(admin, '/logg-inn'), '/');
        expect(adminRedirect(admin, '/'), isNull);
        expect(adminRedirect(admin, '/eskaleringer'), isNull);
        expect(adminRedirect(admin, '/eskalering/x_1'), isNull);
        expect(adminRedirect(SignedIn(staffSession()), '/'), '/ingen-tilgang');
        expect(
          adminRedirect(SignedIn(substituteSession()), '/'),
          '/ingen-tilgang',
        );
      },
    );

    test('sends everyone who is not logged in to the login', () {
      expect(adminRedirect(const SignedOut(), '/'), '/logg-inn');
      expect(adminRedirect(const SignedOut(), '/logg-inn'), isNull);
    });
  });

  test('the menu and the pages agree', () {
    expect(sectionOf('/'), AdminSection.today);
    expect(sectionOf('/eskaleringer'), AdminSection.escalations);
    expect(sectionOf('/eskalering/shift-7b_2'), AdminSection.escalations);
    expect(sectionLocation(AdminSection.escalations), '/eskaleringer');
    expect(escalationLocation('a b'), '/eskalering/a%20b');
  });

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
            testDayShift('shift-5b', className: '5B', deadline: '07:52'),
          ]
          ..escalations = [testEscalation()];
  });

  void widePage(WidgetTester tester) {
    tester.view.physicalSize = const Size(1440, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Widget app({Session? session}) => AdminApp(
    authService: FakeAuthService(session: session),
    adminData: data,
    adminActions: actions,
    clock: () => DateTime(2026, 11, 19, 7, 30),
    ticks: const Stream.empty(),
  );

  testWidgets('starts on the login when nobody is logged in', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Logg inn med telefonnummeret ditt'), findsOneWidget);
  });

  testWidgets('the principal lands on the day, with the menu', (tester) async {
    widePage(tester);
    await tester.pumpWidget(app(session: staffSession(admin: true)));
    await tester.pumpAndSettle();
    expect(find.text('Torsdag 19. november'), findsOneWidget);
    expect(find.text('Bjørkelia skole'), findsOneWidget);
    expect(find.text('Rita Rektorsen'), findsOneWidget);
    expect(find.byKey(const Key('nav-escalations')), findsOneWidget);
  });

  testWidgets('from Løs nå to the escalation and back', (tester) async {
    widePage(tester);
    await tester.pumpWidget(app(session: staffSession(admin: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('solve-shift-7b')));
    await tester.pumpAndSettle();
    expect(find.text(AdminTexts.candidates), findsOneWidget);
    await tester.tap(find.text(AdminTexts.backToday));
    await tester.pumpAndSettle();
    expect(find.text('Torsdag 19. november'), findsOneWidget);
  });

  testWidgets('the list of escalations from the menu', (tester) async {
    widePage(tester);
    await tester.pumpWidget(app(session: staffSession(admin: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-escalations')));
    await tester.pumpAndSettle();
    expect(find.text(AdminTexts.escalationsTitle), findsWidgets);
    await tester.tap(find.byKey(const Key('escalation-shift-7b_2')));
    await tester.pumpAndSettle();
    expect(find.text(AdminTexts.candidates), findsOneWidget);
  });

  testWidgets('logs out from the menu', (tester) async {
    widePage(tester);
    await tester.pumpWidget(app(session: staffSession(admin: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(AdminTexts.signOut));
    await tester.pumpAndSettle();
    expect(find.text('Logg inn med telefonnummeret ditt'), findsOneWidget);
  });

  testWidgets('stops a teacher who is not admin', (tester) async {
    await tester.pumpWidget(app(session: staffSession()));
    await tester.pumpAndSettle();
    expect(find.text('Du har ikke tilgang til admin'), findsOneWidget);
  });
}
