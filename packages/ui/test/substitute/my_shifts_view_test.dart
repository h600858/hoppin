import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// "Mine oppdrag" on screen. It is 06:40 local on Thursday 19 November. Kari
// has s1 today (confirmed), s3 tomorrow (said yes, in the undo window) and
// had s2 on Monday.

/// A shift of hers on [day] in November, 08:30 to 14:00 local.
Shift _hers(int day, ShiftStatus status) => testShift(
  date: LocalDate(2026, 11, day),
  startsAt: DateTime(2026, 11, day, 8, 30),
  endsAt: DateTime(2026, 11, day, 14),
  status: status,
  assignedSubstituteId: 'sub-kari',
);

void main() {
  late FakeSubstituteData data;
  final opened = <String>[];
  var unavailable = 0;

  setUp(() {
    opened.clear();
    unavailable = 0;
    data =
        FakeSubstituteData()
          ..offers = [testOffer('s3', status: OfferStatus.accepted)]
          ..shifts = {
            's1': Doc('s1', _hers(19, ShiftStatus.confirmed)),
            's2': Doc('s2', _hers(16, ShiftStatus.completed)),
            's3': Doc('s3', _hers(20, ShiftStatus.claimed)),
          }
          ..assignments = [testAssignment('s1'), testAssignment('s2')]
          ..profile = testSubstitute()
          ..schools = {'bjorkelia': testSchool()};
  });

  // BlocProvider makes the cubits and closes them when the test takes the
  // screen down. Awaiting close() in a widget test hangs (step 9B1).
  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final clock = DateTime(2026, 11, 19, 6, 40);
    await tester.pumpWidget(
      MaterialApp(
        theme: innhoppTheme(),
        home: Scaffold(
          body: MultiBlocProvider(
            providers: [
              BlocProvider(
                create:
                    (_) => DayCubit(
                      data: data,
                      substituteId: 'sub-kari',
                      clock: () => clock,
                      ticks: const Stream<void>.empty(),
                    )..start(),
              ),
              BlocProvider(
                create:
                    (_) => ProfileCubit(
                      data: data,
                      substituteId: 'sub-kari',
                      clock: () => clock,
                    )..start(),
              ),
            ],
            child: MyShiftsView(
              onOpenOffer: opened.add,
              onSetUnavailable: () => unavailable++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the coming shifts by day, with their labels', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text(SubstituteTexts.myShiftsTitle), findsOneWidget);
    expect(find.text('I dag · torsdag 19. november'), findsOneWidget);
    expect(find.text('I morgen · fredag 20. november'), findsOneWidget);
    expect(find.text('Bekreftet'), findsOneWidget);
    expect(find.text('Venter på bekreftelse'), findsOneWidget);
    expect(find.text('Bjørkelia skole · rom 204'), findsNWidgets(2));
    // Monday, today and tomorrow are all this week.
    expect(find.text('3 oppdrag denne uka'), findsOneWidget);
    expect(find.text('Du har sagt maks 3 dager i uka.'), findsOneWidget);
  });

  testWidgets('Tidligere shows what is done', (tester) async {
    await pump(tester);
    await tester.tap(find.text(SubstituteTexts.tabPast));
    await tester.pumpAndSettle();
    expect(find.text('Mandag 16. november'), findsOneWidget);
    expect(find.text('Fullført'), findsOneWidget);
  });

  testWidgets('a shift from an offer opens it; the button sets her away', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('my-shift-s3')));
    // From the seed, without an offer: nothing to open.
    await tester.tap(find.byKey(const Key('my-shift-s1')));
    await tester.tap(find.text(SubstituteTexts.setUnavailable));
    expect(opened, ['s3_sub-kari']);
    expect(unavailable, 1);
  });

  testWidgets('says so when there is nothing yet', (tester) async {
    data
      ..offers = []
      ..assignments = [];
    await pump(tester);
    expect(find.text(SubstituteTexts.noUpcoming), findsOneWidget);
    expect(find.text('0 oppdrag denne uka'), findsOneWidget);
  });
}
