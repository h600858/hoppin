import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// «Når jeg vil jobbe» on screen.

void main() {
  late FakeSubstituteActions actions;
  var saved = 0;

  setUp(() {
    saved = 0;
    actions = FakeSubstituteActions();
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: innhoppTheme(),
        home: BlocProvider(
          create:
              (_) => PreferencesCubit(
                actions: actions,
                current: testPreferences(),
              ),
          child: PreferencesView(onClose: () {}, onSaved: () => saved++),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows her preferences', (tester) async {
    await pump(tester);
    expect(find.text('08:00'), findsOneWidget);
    expect(find.text('15:30'), findsOneWidget);
    final monday = tester.widget<FilterChip>(
      find.byKey(const Key('weekday-1')),
    );
    final wednesday = tester.widget<FilterChip>(
      find.byKey(const Key('weekday-3')),
    );
    expect(monday.selected, isTrue);
    expect(wednesday.selected, isFalse);
  });

  testWidgets('saves a change, and says so', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('weekday-3')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(SubstituteTexts.save));
    await tester.pumpAndSettle();
    expect(actions.calls, ['updatePreferences']);
    expect(saved, 1);
  });

  testWidgets('refuses no days, before anything is sent', (tester) async {
    await pump(tester);
    for (final day in [1, 2, 4]) {
      await tester.tap(find.byKey(Key('weekday-$day')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text(SubstituteTexts.save));
    await tester.pumpAndSettle();
    expect(find.text('Velg minst én dag.'), findsOneWidget);
    expect(actions.calls, isEmpty);
    expect(saved, 0);
  });

  testWidgets('says when it did not arrive', (tester) async {
    actions.failure = const ActionFailure('unavailable');
    await pump(tester);
    await tester.tap(find.text(SubstituteTexts.save));
    await tester.pumpAndSettle();
    expect(find.text(SubstituteTexts.saveFailed), findsOneWidget);
  });
}
