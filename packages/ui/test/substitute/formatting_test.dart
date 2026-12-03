import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/src/substitute/formatting.dart';
import 'package:ui/testing.dart';

// The times are built in the test machine's own time zone, so the tests pass
// in Oslo and in CI alike.

void main() {
  final thursday = LocalDate(2026, 11, 19);

  test('dates', () {
    expect(weekdayOf(thursday), 4);
    expect(weekdayShortText(thursday), 'tor');
    expect(shortDateText(thursday), 'Tor 19. nov');
    expect(longDateText(thursday), 'torsdag 19. november');
    expect(shortDateText(LocalDate(2026, 3, 1)), 'Søn 1. mars');
  });

  test('day headings', () {
    expect(dayHeadingText(thursday, thursday), 'I dag');
    expect(dayHeadingText(LocalDate(2026, 11, 20), thursday), 'I morgen');
    expect(
      dayHeadingText(LocalDate(2026, 11, 23), thursday),
      'Mandag 23. november',
    );
  });

  test('moving between days and weeks', () {
    expect(addDays(thursday, 1), LocalDate(2026, 11, 20));
    expect(addDays(LocalDate(2026, 11, 30), 1), LocalDate(2026, 12, 1));
    expect(mondayOf(thursday), LocalDate(2026, 11, 16));
    expect(mondayOf(LocalDate(2026, 11, 16)), LocalDate(2026, 11, 16));
    expect(mondayOf(LocalDate(2026, 11, 22)), LocalDate(2026, 11, 16));
  });

  test('clock times in the phone time zone', () {
    expect(clockText(DateTime(2026, 11, 19, 8, 5)), '08:05');
    expect(
      timeRangeText(DateTime(2026, 11, 19, 8, 30), DateTime(2026, 11, 19, 14)),
      '08:30 til 14:00',
    );
    expect(localDateOf(DateTime(2026, 11, 19, 23, 59)), thursday);
  });

  test('durations', () {
    expect(durationText(const Duration(seconds: 59)), 'under 1 min');
    expect(durationText(const Duration(minutes: 24, seconds: 30)), '24 min');
    expect(durationText(const Duration(hours: 1, minutes: 5)), '1 t 5 min');
    expect(durationText(const Duration(hours: 2)), '2 t');
  });

  test('shift titles', () {
    expect(shiftTitleText(testShift()), '5A · Norsk');
    final start = DateTime.utc(2026, 11, 19, 7, 30);
    Lesson lesson(String? className, Subject? subject, String? room) => Lesson(
      startsAt: start,
      endsAt: start,
      className: className,
      subject: subject,
      grade: null,
      room: room,
      timetableEntryId: null,
    );
    final two = testShift(
      lessons: [
        lesson('5A', Subject.norsk, '204'),
        lesson('5A', Subject.matematikk, '112'),
        lesson('5B', Subject.kunstOgHandverk, '112'),
      ],
    );
    expect(
      shiftTitleText(two),
      '5A, 5B · Norsk, Matematikk og kunst og håndverk',
    );
    expect(roomsText(two), 'rom 204, 112');
    final sfo = testShift(role: Role.sfo, lessons: [lesson(null, null, null)]);
    expect(shiftTitleText(sfo), 'SFO');
    expect(roomsText(sfo), isNull);
  });

  group('step 9B2', () {
    test('dates, times and initials', () {
      expect(numericDateText(LocalDate(2029, 6, 14)), '14.06.2029');
      expect(localTimeText(LocalTime(8, 0)), '08:00');
      expect(weekdayNumberShortText(1), 'man');
      expect(weekdayNumberShortText(4), 'tor');
      expect(initialsOf('Kari Nes'), 'KN');
      expect(initialsOf('  kari  '), 'K');
      expect(initialsOf('Anne Marie Berg'), 'AB');
      expect(initialsOf(''), '?');
    });

    test('grades in runs', () {
      expect(gradesText([1, 2, 3, 4, 5, 6, 7]), '1 til 7');
      expect(gradesText([5]), '5');
      expect(gradesText([1, 3, 5]), '1, 3 og 5');
      expect(gradesText([4, 1, 2]), '1, 2 og 4');
      expect(gradesText([1, 2, 3, 6, 8, 9, 10]), '1 til 3, 6 og 8 til 10');
      expect(gradesText([]), '');
    });

    test('what she can teach', () {
      expect(
        teachingText(
          const TeachingSubject(
            subject: Subject.matematikk,
            grades: [1, 2, 3, 4, 5, 6, 7],
            level: 2,
          ),
        ),
        'Matematikk 1 til 7',
      );
      expect(jobRoleText(Role.sfo), 'SFO');
    });

    test('periods, with the end exclusive', () {
      // Built as local times, so the test passes in every time zone.
      expect(
        periodText(DateTime(2026, 11, 20), DateTime(2026, 11, 21)),
        'Fre 20. nov',
      );
      expect(
        periodText(DateTime(2026, 11, 19, 10, 15), DateTime(2026, 11, 20)),
        'Tor 19. nov fra 10:15',
      );
      expect(
        periodText(DateTime(2026, 11, 19), DateTime(2026, 11, 21)),
        'Tor 19. nov til fre 20. nov',
      );
      expect(startOfLocalDay(LocalDate(2026, 11, 19)), DateTime(2026, 11, 19));
    });
  });
}
