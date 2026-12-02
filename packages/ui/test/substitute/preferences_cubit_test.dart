import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// PreferencesCubit (step 9B2): a draft, checked here and on the server.

void main() {
  late FakeSubstituteActions actions;

  PreferencesCubit build() =>
      PreferencesCubit(actions: actions, current: testPreferences());

  setUp(() => actions = FakeSubstituteActions());

  test('changes the draft, and saves nothing until she presses Lagre', () {
    final cubit =
        build()
          ..toggleWeekday(2)
          ..toggleWeekday(5)
          ..toggleGrade(5)
          ..setEarliest(LocalTime(9, 0))
          ..setLatest(LocalTime(14, 0))
          ..setMaxDays(2)
          ..setChannel(NotificationChannel.sms);
    final draft = cubit.state.draft;
    expect(draft.weekdays, [1, 4, 5]);
    expect(draft.preferredGrades, [5]);
    expect(localTimeText(draft.earliestStart), '09:00');
    expect(localTimeText(draft.latestEnd), '14:00');
    expect(draft.maxDaysPerWeek, 2);
    expect(draft.notificationChannel, NotificationChannel.sms);
    expect(cubit.state.status, SaveStatus.editing);
    expect(actions.calls, isEmpty);
  });

  test('saves', () async {
    final cubit = build()..setMaxDays(2);
    await cubit.save();
    expect(actions.calls, ['updatePreferences']);
    expect(cubit.state.status, SaveStatus.saved);
  });

  test(
    'refuses no days, and an end before the start, without a call',
    () async {
      final cubit =
          build()
            ..toggleWeekday(1)
            ..toggleWeekday(2)
            ..toggleWeekday(4);
      await cubit.save();
      expect(cubit.state.status, SaveStatus.refused);
      expect(cubit.state.refusal, PreferencesRefusal.noWeekdays);

      cubit
        ..toggleWeekday(1)
        ..setEarliest(LocalTime(16, 0));
      expect(cubit.state.status, SaveStatus.editing);
      await cubit.save();
      expect(cubit.state.refusal, PreferencesRefusal.earliestAfterLatest);
      expect(actions.calls, isEmpty);
    },
  );

  test('shows the refusal from the server', () async {
    actions.preferencesResult = PreferencesRefusal.noWeekdays;
    final cubit = build();
    await cubit.save();
    expect(cubit.state.status, SaveStatus.refused);
    expect(cubit.state.refusal, PreferencesRefusal.noWeekdays);
  });

  test('says when it did not arrive', () async {
    actions.failure = const ActionFailure('unavailable');
    final cubit = build();
    await cubit.save();
    expect(cubit.state.status, SaveStatus.failed);
  });
}
