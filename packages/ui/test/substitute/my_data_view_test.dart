import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// «Alt som er lagret om meg» on screen, with one of everything.

void main() {
  late FakeSubstituteActions actions;

  setUp(() => actions = FakeSubstituteActions()..myDataResult = testMyData());

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: innhoppTheme(),
        home: BlocProvider(
          create: (_) => MyDataCubit(actions: actions)..load(),
          child: MyDataView(onClose: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows every section', (tester) async {
    await pump(tester);
    for (final section in [
      SubstituteTexts.sectionProfile,
      SubstituteTexts.sectionStats,
      SubstituteTexts.sectionOffers,
      SubstituteTexts.sectionAssignments,
      SubstituteTexts.sectionPeriods,
      SubstituteTexts.sectionMessages,
      SubstituteTexts.sectionNotAsked,
    ]) {
      expect(find.text(section.toUpperCase()), findsOneWidget, reason: section);
    }
    expect(find.text('+4700000101'), findsOneWidget);
    expect(find.text('7B, fra 01.09.2026'), findsOneWidget);
    expect(find.text('Nær familie i klassen.'), findsOneWidget);
    expect(find.text('5A · Norsk · Sa ja'), findsOneWidget);
    expect(find.text('Er utenfor tidene du har oppgitt'), findsOneWidget);
    expect(
      find.text(
        'Vikar i dag 08:30: Bjørkelia skole, 5A norsk. Svar innen 07:00.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('says so when it fails, and tries again', (tester) async {
    actions.failure = const ActionFailure('unavailable');
    await pump(tester);
    expect(find.text(SubstituteTexts.myDataFailed), findsOneWidget);
    actions.failure = null;
    await tester.tap(find.text(SubstituteTexts.retry));
    await tester.pumpAndSettle();
    expect(
      find.text(SubstituteTexts.sectionProfile.toUpperCase()),
      findsOneWidget,
    );
  });
}
