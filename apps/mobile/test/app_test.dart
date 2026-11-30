import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/main.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

void main() {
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

    test('sends everyone else to the login, and stays when already there', () {
      expect(mobileRedirect(const SignedOut(), '/vikar'), '/logg-inn');
      expect(
        mobileRedirect(const NotLinked(LinkRefusal.notRegistered), '/ansatt'),
        '/logg-inn',
      );
      expect(mobileRedirect(const SignedOut(), '/logg-inn'), isNull);
      expect(mobileRedirect(SignedIn(substituteSession()), '/vikar'), isNull);
    });
  });

  testWidgets('starts on the login when nobody is logged in', (tester) async {
    await tester.pumpWidget(MobileApp(authService: FakeAuthService()));
    await tester.pumpAndSettle();
    expect(find.text('Logg inn med telefonnummeret ditt'), findsOneWidget);
  });

  testWidgets('goes straight to the start page for a linked substitute', (
    tester,
  ) async {
    await tester.pumpWidget(
      MobileApp(authService: FakeAuthService(session: substituteSession())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Du er logget inn som vikar.'), findsOneWidget);
  });

  testWidgets('logs in a substitute from start to finish', (tester) async {
    await tester.pumpWidget(MobileApp(authService: FakeAuthService()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '00000101');
    await tester.tap(find.text('Send kode'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Logg inn'));
    await tester.pumpAndSettle();
    expect(find.text('Du er logget inn som vikar.'), findsOneWidget);

    await tester.tap(find.text('Logg ut'));
    await tester.pumpAndSettle();
    expect(find.text('Logg inn med telefonnummeret ditt'), findsOneWidget);
  });
}
