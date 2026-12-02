import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// «Sett meg utilgjengelig» on screen. 06:40 local on Thursday 19 November.

void main() {
  late FakeSubstituteData data;
  late FakeSubstituteActions actions;
  var closed = 0;
  final now = DateTime(2026, 11, 19, 6, 40);

  setUp(() {
    closed = 0;
    actions = FakeSubstituteActions();
    data =
        FakeSubstituteData()
          ..profile = testSubstitute()
          ..availability = [
            testPeriod(),
            testPeriod(
              id: 'av-school',
              startsAt: DateTime(2026, 11, 24),
              endsAt: DateTime(2026, 11, 25),
              source: AvailabilitySource.admin,
            ),
          ];
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: innhoppTheme(),
        home: MultiBlocProvider(
          providers: [
            BlocProvider(
              create:
                  (_) => ProfileCubit(
                    data: data,
                    substituteId: 'sub-kari',
                    clock: () => now,
                  )..start(),
            ),
            BlocProvider(
              create:
                  (_) => UnavailableCubit(actions: actions, clock: () => now),
            ),
          ],
          child: UnavailableView(onClose: () => closed++),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the rest of today is chosen, and tomorrow is one tap away', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Tor 19. nov fra 06:40'), findsOneWidget);
    await tester.tap(find.text(SubstituteTexts.tomorrow));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chosen-period')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('chosen-period'))).data,
      'Fre 20. nov',
    );
  });

  testWidgets('saves, and tells what happened to offers and shifts', (
    tester,
  ) async {
    actions.unavailableResult = const UnavailableResult(
      refusal: null,
      availabilityId: 'av-2',
      declinedOfferIds: ['o1'],
      conflictingShiftIds: ['s9'],
    );
    await pump(tester);
    await tester.tap(
      find.widgetWithText(FilledButton, SubstituteTexts.setUnavailable),
    );
    await tester.pumpAndSettle();
    expect(actions.calls.single, startsWith('setUnavailable'));
    expect(find.text(SubstituteTexts.unavailableSaved), findsOneWidget);
    expect(
      find.text('Vi har sagt nei for deg til ett åpent tilbud.'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Du har allerede ett oppdrag i perioden. Ring skolen hvis du ikke '
        'kan ta det.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text(SubstituteTexts.close));
    expect(closed, 1);
  });

  testWidgets('lists her periods; only her own can be removed', (tester) async {
    await pump(tester);
    expect(find.text('Fre 20. nov'), findsOneWidget);
    expect(find.text('Tir 24. nov'), findsOneWidget);
    expect(find.text(SubstituteTexts.setBySchool), findsOneWidget);
    expect(find.text(SubstituteTexts.remove), findsOneWidget);
    await tester.tap(find.text(SubstituteTexts.remove));
    await tester.pumpAndSettle();
    expect(actions.calls, ['removeUnavailable av-1']);
  });

  testWidgets('shows the refusal', (tester) async {
    actions.unavailableResult = const UnavailableResult(
      refusal: UnavailableRefusal.inThePast,
      availabilityId: null,
      declinedOfferIds: [],
      conflictingShiftIds: [],
    );
    await pump(tester);
    await tester.tap(
      find.widgetWithText(FilledButton, SubstituteTexts.setUnavailable),
    );
    await tester.pumpAndSettle();
    expect(find.text('Perioden er allerede over.'), findsOneWidget);
  });
}
