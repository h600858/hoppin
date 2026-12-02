import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// ProfileCubit (step 9B2). Kari's profile, stats, school and periods come
// from FakeSubstituteData. It is 06:40 local on Thursday 19 November.

void main() {
  late FakeSubstituteData data;
  final now = DateTime(2026, 11, 19, 6, 40);

  ProfileCubit build() =>
      ProfileCubit(data: data, substituteId: 'sub-kari', clock: () => now);

  setUp(() {
    data =
        FakeSubstituteData()
          ..profile = testSubstitute()
          ..stats = testStats()
          ..schools = {'bjorkelia': testSchool()};
  });

  test('shows the profile, the stats and the school', () async {
    final cubit = build();
    expect(cubit.state.status, ProfileStatus.loading);
    cubit.start();
    await _settle();
    final state = cubit.state;
    expect(state.status, ProfileStatus.ready);
    expect(state.profile!.name, 'Kari Nes');
    expect(state.stats!.assignmentsLast30Days, 7);
    expect(state.schoolNames, ['Bjørkelia skole']);
    await cubit.close();
  });

  test('a new substitute has no stats', () async {
    data.stats = null;
    final cubit = build()..start();
    await _settle();
    expect(cubit.state.status, ProfileStatus.ready);
    expect(cubit.state.stats, isNull);
    await cubit.close();
  });

  test(
    'periods: only unavailable ones not yet over, first one first',
    () async {
      data.availability = [
        testPeriod(
          id: 'later',
          startsAt: DateTime(2026, 11, 23),
          endsAt: DateTime(2026, 11, 24),
        ),
        testPeriod(),
        // Over.
        testPeriod(
          id: 'over',
          startsAt: DateTime(2026, 11, 18),
          endsAt: DateTime(2026, 11, 19),
        ),
      ];
      final cubit = build()..start();
      await _settle();
      expect(cubit.state.periods.map((p) => p.id), ['av-1', 'later']);
      await cubit.close();
    },
  );

  test('follows changes, such as new preferences', () async {
    final cubit = build()..start();
    await _settle();
    data.profile = testSubstitute(
      preferences: testPreferences(maxDaysPerWeek: 2),
    );
    data.changed();
    await _settle();
    expect(cubit.state.profile!.preferences.maxDaysPerWeek, 2);
    await cubit.close();
  });

  test('fails when the profile cannot be read, and starts over', () async {
    data.profile = null;
    final cubit = build()..start();
    await _settle();
    expect(cubit.state.status, ProfileStatus.failed);

    data.profile = testSubstitute();
    await cubit.retry();
    await _settle();
    expect(cubit.state.status, ProfileStatus.ready);
    await cubit.close();
  });
}

/// Lets the streams deliver.
Future<void> _settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
