import 'package:domain/domain.dart';
import 'package:test/test.dart';

import 'support/builders.dart';

// lessonsOn (step 10B). Thursday 19 November 2026 is ISO weekday 4.

final _thursday = LocalDate(2026, 11, 19);

void main() {
  test('isoWeekdayOf', () {
    expect(isoWeekdayOf(LocalDate(2026, 11, 16)), 1);
    expect(isoWeekdayOf(_thursday), 4);
    expect(isoWeekdayOf(LocalDate(2026, 11, 22)), 7);
  });

  test('only entries on the weekday of the date', () {
    final lessons = lessonsOn([
      testEntry(),
      testEntry(weekday: 3, className: '6A'),
    ], _thursday);
    expect(lessons.map((e) => e.className), ['5A']);
  });

  test('sorted by start, then class, with null last', () {
    final lessons = lessonsOn([
      testEntry(start: '12:15', end: '13:00', className: '6A'),
      testEntry(start: '09:15', end: '10:00', className: '5B'),
      testEntry(start: '09:15', end: '10:00', className: null, subject: null),
      testEntry(start: '09:15', end: '10:00', className: '5A'),
    ], _thursday);
    expect(lessons.map((e) => e.className), ['5A', '5B', null, '6A']);
  });

  test('valid from and to, both days counted', () {
    final lessons = lessonsOn([
      testEntry(className: 'starts today', validFrom: _thursday),
      testEntry(className: 'ends today', validTo: _thursday),
      testEntry(className: 'not yet', validFrom: LocalDate(2026, 11, 20)),
      testEntry(className: 'over', validTo: LocalDate(2026, 11, 18)),
    ], _thursday);
    expect(lessons.map((e) => e.className), ['ends today', 'starts today']);
  });

  test('nothing that day gives an empty list', () {
    expect(lessonsOn([testEntry()], LocalDate(2026, 11, 20)), isEmpty);
  });
}
