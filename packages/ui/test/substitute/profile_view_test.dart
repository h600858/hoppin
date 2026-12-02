import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// "Min profil" on screen (sketch 04), with Kari from the seed.

void main() {
  late FakeSubstituteData data;
  final taps = <String>[];

  setUp(() {
    taps.clear();
    data =
        FakeSubstituteData()
          ..profile = testSubstitute()
          ..stats = testStats()
          ..schools = {'bjorkelia': testSchool()};
  });

  // BlocProvider makes the cubit and closes it when the screen goes down.
  Future<void> pump(WidgetTester tester, {LocalDate? today}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: innhoppTheme(),
        home: Scaffold(
          body: BlocProvider(
            create:
                (_) => ProfileCubit(
                  data: data,
                  substituteId: 'sub-kari',
                  clock: () => DateTime(2026, 11, 19, 6, 40),
                )..start(),
            child: ProfileView(
              today: today ?? LocalDate(2026, 11, 19),
              onEditPreferences: () => taps.add('edit'),
              onSetUnavailable: () => taps.add('unavailable'),
              onOpenMyData: () => taps.add('my data'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows who she is, what she teaches and when she works', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text(SubstituteTexts.profileTitle), findsOneWidget);
    expect(find.text('KN'), findsOneWidget);
    expect(find.text('Kari Nes'), findsOneWidget);
    expect(find.text('Vikar · Bjørkelia skole'), findsOneWidget);
    expect(find.text('Politiattest gyldig til 14.06.2029'), findsOneWidget);
    expect(find.text('Matematikk 1 til 7'), findsOneWidget);
    expect(find.text('Norsk 1 til 7'), findsOneWidget);
    expect(find.text('Naturfag 1 til 4'), findsOneWidget);
    expect(find.text('SFO'), findsOneWidget);
    expect(
      find.text('Maks 3 dager i uken · tidligst 08:00 · senest 15:30'),
      findsOneWidget,
    );
  });

  testWidgets('shows what the system knows, as on the sketch', (tester) async {
    await pump(tester);
    expect(find.text(SubstituteTexts.assignmentsLast30), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('82 %'), findsOneWidget);
    // 1A has no visits, and only three are shown.
    expect(find.text('5B, 6A, 3C'), findsOneWidget);
  });

  testWidgets('the links and buttons', (tester) async {
    await pump(tester);
    await tester.tap(find.text(SubstituteTexts.edit));
    await tester.tap(find.text(SubstituteTexts.seeAll));
    await tester.tap(find.text(SubstituteTexts.setUnavailable));
    expect(taps, ['edit', 'my data', 'unavailable']);
  });

  testWidgets('an expired certificate, and no history yet', (tester) async {
    data.stats = null;
    await pump(tester, today: LocalDate(2029, 6, 15));
    expect(find.text('Politiattesten gikk ut 14.06.2029'), findsOneWidget);
    expect(find.text(SubstituteTexts.noHistory), findsOneWidget);
  });

  testWidgets('no certificate', (tester) async {
    data.profile = testSubstitute(withPoliceCertificate: false);
    await pump(tester);
    expect(find.text(SubstituteTexts.policeMissing), findsOneWidget);
  });

  test('knownClasses and yesShareText', () {
    expect(knownClasses(testStats()), ['5B', '6A', '3C']);
    expect(yesShareText(testStats()), '82 %');
  });
}
