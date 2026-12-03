import '../models/timetable_entry.dart';
import '../values/local_date.dart';

/// Her lessons and duties on a date, from the timetable (step 10B, «Timene
/// dine denne dagen» in MeldFravaer.html). The Dart side of entriesOn in
/// functions/src/domain/shift_builder.ts, for the screen only: the server
/// builds the shifts itself.
///
/// An entry counts when:
///   - its weekday is the date's ISO weekday (Monday 1, Sunday 7), and
///   - validFrom is on or before the date, and
///   - validTo is null, or on or after the date.
/// Sorted by startTime, then by className (null last), so the list is the
/// same every time.
///
/// Helpers: isoWeekdayOf(date) below, and compareTo on LocalDate and
/// LocalTime.
///
/// Written by Eirik in step 10B. The tests in lessons_on_test.dart say what
/// it must do.
List<TimetableEntry> lessonsOn(List<TimetableEntry> entries, LocalDate date) {
  final weekday = isoWeekdayOf(date);
  final lessons = [
    for (final entry in entries)
      if (entry.weekday == weekday &&
          entry.validFrom.compareTo(date) <= 0 &&
          (entry.validTo == null || entry.validTo!.compareTo(date) >= 0))
        entry,
  ];
  lessons.sort((a, b) {
    final byStart = a.startTime.compareTo(b.startTime);
    if (byStart != 0) return byStart;
    final first = a.className;
    final second = b.className;
    if (first == second) return 0;
    if (first == null) return 1;
    if (second == null) return -1;
    return first.compareTo(second);
  });
  return lessons;
}

/// Monday 1, Sunday 7.
int isoWeekdayOf(LocalDate date) =>
    DateTime.utc(date.year, date.month, date.day).weekday;
