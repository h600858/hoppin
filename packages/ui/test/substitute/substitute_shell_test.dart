import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/ui.dart';

void main() {
  testWidgets('shows the three tabs and says which one was chosen', (
    tester,
  ) async {
    final chosen = <SubstituteTab>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: innhoppTheme(),
        home: SubstituteShell(
          tab: SubstituteTab.day,
          onSelect: chosen.add,
          child: const Text('innhold'),
        ),
      ),
    );
    expect(find.text('innhold'), findsOneWidget);
    expect(find.text(SubstituteTexts.navDay), findsOneWidget);
    expect(find.text(SubstituteTexts.navShifts), findsOneWidget);
    expect(find.text(SubstituteTexts.navProfile), findsOneWidget);

    await tester.tap(find.text(SubstituteTexts.navProfile));
    await tester.tap(find.text(SubstituteTexts.navShifts));
    expect(chosen, [SubstituteTab.profile, SubstituteTab.shifts]);
  });
}
