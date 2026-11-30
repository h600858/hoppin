import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// The login screens with a real AuthCubit and a fake AuthService.

Future<AuthCubit> _pump(WidgetTester tester, FakeAuthService service) async {
  final cubit = AuthCubit(service);
  await tester.pumpWidget(
    BlocProvider.value(
      value: cubit,
      child: MaterialApp(theme: innhoppTheme(), home: const SignInView()),
    ),
  );
  await cubit.start();
  await tester.pumpAndSettle();
  return cubit;
}

Future<void> _typeAndTap(
  WidgetTester tester,
  String text,
  String button,
) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.widgetWithText(FilledButton, button));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('goes from phone number to code to logged in', (tester) async {
    final service = FakeAuthService();
    final cubit = await _pump(tester, service);
    expect(find.text('Logg inn med telefonnummeret ditt'), findsOneWidget);

    await _typeAndTap(tester, '412 34 567', 'Send kode');
    expect(find.text('Skriv inn koden'), findsOneWidget);
    expect(find.textContaining('+4741234567'), findsOneWidget);

    await _typeAndTap(tester, '123456', 'Logg inn');
    expect(cubit.state, isA<SignedIn>());
    expect(service.calls, [
      'currentSession',
      'sendCode +4741234567',
      'verifyCode 123456',
      'linkAccount',
    ]);
    await cubit.close();
  });

  testWidgets('says so when the number is not a mobile number', (tester) async {
    final cubit = await _pump(tester, FakeAuthService());
    await _typeAndTap(tester, '1234', 'Send kode');
    expect(
      find.text(failureText(AuthFailureCode.invalidPhoneNumber)),
      findsOneWidget,
    );
    await cubit.close();
  });

  testWidgets(
    'keeps the code step with an error for a wrong code, and lets you change number',
    (tester) async {
      final cubit = await _pump(tester, FakeAuthService());
      await _typeAndTap(tester, '41234567', 'Send kode');
      await _typeAndTap(tester, '999999', 'Logg inn');
      expect(
        find.text(failureText(AuthFailureCode.invalidCode)),
        findsOneWidget,
      );

      await tester.tap(find.text('Bruk et annet nummer'));
      await tester.pumpAndSettle();
      expect(find.text('Logg inn med telefonnummeret ditt'), findsOneWidget);
      await cubit.close();
    },
  );

  testWidgets('tells someone who is not registered to contact the school', (
    tester,
  ) async {
    final service = FakeAuthService(
      linkResult: const LinkRefused(LinkRefusal.notRegistered),
    );
    final cubit = await _pump(tester, service);
    await _typeAndTap(tester, '41234567', 'Send kode');
    await _typeAndTap(tester, '123456', 'Logg inn');

    expect(find.text('Nummeret ditt er ikke registrert'), findsOneWidget);
    expect(
      find.text('Ta kontakt med skolen, så legger de deg inn.'),
      findsOneWidget,
    );
    expect(service.calls.last, 'signOut');
    await cubit.close();
  });

  testWidgets('meets the accessibility guidelines (rule 13)', (tester) async {
    final handle = tester.ensureSemantics();
    final cubit = await _pump(tester, FakeAuthService());
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));

    await _typeAndTap(tester, '41234567', 'Send kode');
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
    await cubit.close();
  });

  testWidgets('works with 200 % text', (tester) async {
    final cubit = AuthCubit(FakeAuthService());
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          theme: innhoppTheme(),
          home: const MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(2)),
            child: SignInView(),
          ),
        ),
      ),
    );
    await cubit.start();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Send kode'), findsOneWidget);
    await cubit.close();
  });
}
