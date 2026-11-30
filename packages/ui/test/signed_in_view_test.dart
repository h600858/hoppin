import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

void main() {
  Future<(AuthCubit, FakeAuthService)> pump(
    WidgetTester tester,
    Widget child,
  ) async {
    final service = FakeAuthService();
    final cubit = AuthCubit(service);
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp(theme: innhoppTheme(), home: child),
      ),
    );
    return (cubit, service);
  }

  testWidgets('says who you are logged in as, and logs out', (tester) async {
    final (cubit, service) = await pump(
      tester,
      SignedInView(session: substituteSession(), appName: 'Innhopp'),
    );
    expect(find.text('Du er logget inn som vikar.'), findsOneWidget);

    await tester.tap(find.text('Logg ut'));
    await tester.pumpAndSettle();
    expect(service.calls, ['signOut']);
    await cubit.close();
  });

  testWidgets('names the role for staff and admins', (tester) async {
    expect(roleText(staffSession()), 'ansatt');
    expect(roleText(staffSession(admin: true)), 'administrator');
    expect(roleText(substituteSession()), 'vikar');
  });

  testWidgets('tells a non-admin that admin web is not for them', (
    tester,
  ) async {
    final (cubit, _) = await pump(tester, const NoAdminAccessView());
    expect(find.text('Du har ikke tilgang til admin'), findsOneWidget);
    await cubit.close();
  });
}
