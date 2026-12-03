import 'dart:async';

import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// The offer screen, with fakes. 06:40 local; the offer closes 07:00.

void main() {
  late FakeSubstituteData data;
  late FakeSubstituteActions actions;
  late StreamController<void> ticks;
  var closed = 0;

  setUp(() {
    closed = 0;
    ticks = StreamController<void>.broadcast();
    actions =
        FakeSubstituteActions()
          ..claimResult = ClaimAccepted(DateTime(2026, 11, 19, 6, 41));
    data =
        FakeSubstituteData()
          ..offers = [testOffer('s1', expiresAt: DateTime(2026, 11, 19, 7))]
          ..shifts = {
            's1': Doc(
              's1',
              testShift(
                startsAt: DateTime(2026, 11, 19, 8, 30),
                endsAt: DateTime(2026, 11, 19, 14),
              ),
            ),
          }
          ..schools = {'bjorkelia': testSchool()};
  });

  // BlocProvider makes the cubit and closes it when the test takes the
  // screen down. Awaiting close() in a widget test hangs: the test runs on a
  // fake clock, and close() finishes on the real one.
  Future<void> pump(WidgetTester tester) async {
    // A tall phone, so every button is on screen.
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    OfferAnswerCubit create(BuildContext _) => OfferAnswerCubit(
      data: data,
      actions: actions,
      substituteId: 'sub-kari',
      offerId: 's1_sub-kari',
      clock: () => DateTime(2026, 11, 19, 6, 40),
      ticks: ticks.stream,
      newKey: () => 'key-1',
    )..start();
    await tester.pumpWidget(
      MaterialApp(
        theme: innhoppTheme(),
        home: BlocProvider(
          create: create,
          child: OfferView(onClose: () => closed++),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows what, when, where and why, with the answers', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('BJØRKELIA SKOLE'), findsOneWidget);
    expect(find.text(SubstituteTexts.canYou), findsOneWidget);
    expect(find.text('5A · Norsk'), findsOneWidget);
    expect(find.text('Tor 19. nov'), findsOneWidget);
    expect(find.text('08:30 til 14:00'), findsOneWidget);
    expect(find.text('Bjørkelia skole · rom 204'), findsOneWidget);
    expect(find.text('Du har hatt 5A tolv ganger i høst.'), findsOneWidget);
    expect(find.text('Svar innen 20 min. Først til mølla.'), findsOneWidget);
    expect(find.text(SubstituteTexts.yes), findsOneWidget);
    expect(find.text(SubstituteTexts.no), findsOneWidget);
    expect(find.text(SubstituteTexts.noWholeDay), findsOneWidget);
  });

  testWidgets('shows the note from the teacher (step 10B)', (tester) async {
    data.shifts = {
      's1': Doc(
        's1',
        testShift(
          startsAt: DateTime(2026, 11, 19, 8, 30),
          endsAt: DateTime(2026, 11, 19, 14),
          substituteNote: 'Opplegget ligger på pulten.',
        ),
      ),
    };
    await pump(tester);
    expect(find.text('BESKJED FRA LÆREREN'), findsOneWidget);
    expect(find.text('Opplegget ligger på pulten.'), findsOneWidget);
  });

  testWidgets('yes makes it hers, with an undo button', (tester) async {
    await pump(tester);
    await tester.tap(find.text(SubstituteTexts.yes));
    await tester.pumpAndSettle();
    expect(actions.calls, [
      'markOpened s1_sub-kari',
      'claim s1_sub-kari key-1',
    ]);
    expect(find.text(SubstituteTexts.yours), findsOneWidget);
    expect(find.text(SubstituteTexts.undo), findsOneWidget);
    expect(find.text(SubstituteTexts.yes), findsNothing);

    await tester.tap(find.text(SubstituteTexts.undo));
    await tester.pumpAndSettle();
    expect(find.text(SubstituteTexts.undone), findsOneWidget);
  });

  testWidgets('no thanks her and offers to close', (tester) async {
    await pump(tester);
    await tester.tap(find.text(SubstituteTexts.no));
    await tester.pumpAndSettle();
    expect(actions.calls.last, 'decline s1_sub-kari kan_ikke');
    expect(find.text(SubstituteTexts.declined), findsOneWidget);
    await tester.tap(find.text(SubstituteTexts.close).last);
    expect(closed, 1);
  });

  testWidgets('says the answer did not arrive, and lets her try again', (
    tester,
  ) async {
    actions.failure = const ActionFailure('unavailable');
    await pump(tester);
    await tester.tap(find.text(SubstituteTexts.yes));
    await tester.pumpAndSettle();
    expect(find.text(SubstituteTexts.sendFailed), findsOneWidget);
    expect(find.text(SubstituteTexts.yes), findsOneWidget);
  });

  testWidgets('says not found for an offer that is not hers', (tester) async {
    data.offers = [];
    await pump(tester);
    expect(find.text(SubstituteTexts.notFound), findsOneWidget);
  });
}
