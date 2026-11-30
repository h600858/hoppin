import 'package:admin_web/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

void main() {
  group('adminRedirect', () {
    test(
      'lets admins in, and sends everyone else who is logged in to /ingen-tilgang',
      () {
        expect(
          adminRedirect(SignedIn(staffSession(admin: true)), '/logg-inn'),
          '/',
        );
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

  testWidgets('starts on the login when nobody is logged in', (tester) async {
    await tester.pumpWidget(AdminApp(authService: FakeAuthService()));
    await tester.pumpAndSettle();
    expect(find.text('Logg inn med telefonnummeret ditt'), findsOneWidget);
  });

  testWidgets('lets the principal in', (tester) async {
    await tester.pumpWidget(
      AdminApp(
        authService: FakeAuthService(session: staffSession(admin: true)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Du er logget inn som administrator.'), findsOneWidget);
  });

  testWidgets('stops a teacher who is not admin', (tester) async {
    await tester.pumpWidget(
      AdminApp(authService: FakeAuthService(session: staffSession())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Du har ikke tilgang til admin'), findsOneWidget);
  });
}
