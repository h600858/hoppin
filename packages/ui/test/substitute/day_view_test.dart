import 'dart:async';

import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// "Dagen min" on screen, with FakeSubstituteData. 06:40 local on Thursday
// 19 November; the offer closes 07:00.

void main() {
  late FakeSubstituteData data;
  late StreamController<void> ticks;
  final opened = <String>[];

  setUp(() {
    opened.clear();
    ticks = StreamController<void>.broadcast();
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
    DayCubit create(BuildContext _) => DayCubit(
      data: data,
      substituteId: 'sub-kari',
      clock: () => DateTime(2026, 11, 19, 6, 40),
      ticks: ticks.stream,
    )..start();
    await tester.pumpWidget(
      MaterialApp(
        theme: innhoppTheme(),
        home: Scaffold(
          body: BlocProvider(
            create: create,
            child: DayView(onOpenOffer: opened.add),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the open offer with its label and countdown', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text(SubstituteTexts.dayTitle), findsOneWidget);
    expect(find.text('I dag'), findsOneWidget);
    expect(find.text('08:30 til 14:00'), findsOneWidget);
    expect(find.text('5A · Norsk'), findsOneWidget);
    expect(find.text('Bjørkelia skole · rom 204'), findsOneWidget);
    expect(find.text('Ledig nå'), findsOneWidget);
    expect(find.text('Svar innen 20 min. Først til mølla.'), findsOneWidget);
    expect(
      find.text('Du har ett åpent tilbud. Svar innen 20 min.'),
      findsOneWidget,
    );
  });

  testWidgets('opens the offer from the row and from the dark line', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('day-item-s1')));
    await tester.tap(find.text(SubstituteTexts.openBannerAction));
    expect(opened, ['s1_sub-kari', 's1_sub-kari']);
  });

  testWidgets('another day in the strip shows that day', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(Key('week-day-${LocalDate(2026, 11, 20)}')));
    await tester.pumpAndSettle();
    expect(find.text('I morgen'), findsOneWidget);
    expect(find.text(SubstituteTexts.nothingThisDay), findsOneWidget);
    // The offer on Thursday is still open.
    expect(find.byKey(const Key('open-banner')), findsOneWidget);
  });

  testWidgets('says so when someone else took it', (tester) async {
    await pump(tester);
    data.shifts = {
      's1': Doc(
        's1',
        testShift(
          startsAt: DateTime(2026, 11, 19, 8, 30),
          endsAt: DateTime(2026, 11, 19, 14),
          status: ShiftStatus.claimed,
          assignedSubstituteId: 'sub-ola',
        ),
      ),
    };
    data.changed();
    await tester.pumpAndSettle();
    expect(find.text('Tatt av en annen'), findsOneWidget);
    expect(find.byKey(const Key('open-banner')), findsNothing);
  });
}
