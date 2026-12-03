import 'package:domain/domain.dart';

// Dates, times and shifts as Norwegian text, for the substitute screens.
// Written by hand instead of with the intl package, as on the server
// (functions/src/dispatch/texts.ts), so every text is tested to the letter.
//
// Times are shown in the phone's time zone (step 9B, decision 0016). All the
// pilot schools are in Norway, and the server still works in the school's
// time zone. The day of a shift is its school date, never the phone's.

const _weekdays = [
  'mandag',
  'tirsdag',
  'onsdag',
  'torsdag',
  'fredag',
  'lørdag',
  'søndag',
];
const _months = [
  'januar',
  'februar',
  'mars',
  'april',
  'mai',
  'juni',
  'juli',
  'august',
  'september',
  'oktober',
  'november',
  'desember',
];
const _shortMonths = [
  'jan',
  'feb',
  'mars',
  'april',
  'mai',
  'juni',
  'juli',
  'aug',
  'sept',
  'okt',
  'nov',
  'des',
];

const _subjects = {
  Subject.norsk: 'Norsk',
  Subject.matematikk: 'Matematikk',
  Subject.engelsk: 'Engelsk',
  Subject.naturfag: 'Naturfag',
  Subject.samfunnsfag: 'Samfunnsfag',
  Subject.krle: 'KRLE',
  Subject.kunstOgHandverk: 'Kunst og håndverk',
  Subject.musikk: 'Musikk',
  Subject.matOgHelse: 'Mat og helse',
  Subject.kroppsoving: 'Kroppsøving',
  Subject.fremmedsprak: 'Fremmedspråk',
  Subject.valgfag: 'Valgfag',
  Subject.annet: 'Annet',
};

const _roles = {
  Role.laerer: 'Undervisning',
  Role.assistent: 'Assistent',
  Role.sfo: 'SFO',
};

String _capitalise(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

/// 1 is Monday, as in ISO 8601.
int weekdayOf(LocalDate date) =>
    DateTime.utc(date.year, date.month, date.day).weekday;

/// The phone's date of an instant.
LocalDate localDateOf(DateTime instant) {
  final local = instant.toLocal();
  return LocalDate(local.year, local.month, local.day);
}

LocalDate addDays(LocalDate date, int days) {
  final moved = DateTime.utc(date.year, date.month, date.day + days);
  return LocalDate(moved.year, moved.month, moved.day);
}

/// The Monday of the week the date is in.
LocalDate mondayOf(LocalDate date) => addDays(date, 1 - weekdayOf(date));

/// "08:30", in the phone's time zone.
String clockText(DateTime instant) {
  final local = instant.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}';
}

/// "08:30 til 14:00".
String timeRangeText(DateTime startsAt, DateTime endsAt) =>
    '${clockText(startsAt)} til ${clockText(endsAt)}';

/// "tor", for the week strip.
String weekdayShortText(LocalDate date) =>
    _weekdays[weekdayOf(date) - 1].substring(0, 3);

/// "Tor 19. nov".
String shortDateText(LocalDate date) =>
    '${_capitalise(weekdayShortText(date))} ${date.day}. ${_shortMonths[date.month - 1]}';

/// "torsdag 19. november".
String longDateText(LocalDate date) =>
    '${_weekdays[weekdayOf(date) - 1]} ${date.day}. ${_months[date.month - 1]}';

/// "I dag", "I morgen", or "Torsdag 19. november".
String dayHeadingText(LocalDate date, LocalDate today) {
  if (date == today) return 'I dag';
  if (date == addDays(today, 1)) return 'I morgen';
  return _capitalise(longDateText(date));
}

/// "24 min", "1 t 5 min", "under 1 min". For deadlines and the undo window.
String durationText(Duration left) {
  if (left.inSeconds < 60) return 'under 1 min';
  final hours = left.inHours;
  final minutes = left.inMinutes % 60;
  if (hours == 0) return '$minutes min';
  return minutes == 0 ? '$hours t' : '$hours t $minutes min';
}

/// "Norsk", "Kunst og håndverk".
String subjectText(Subject subject) => _subjects[subject]!;

/// "5A · Norsk og matematikk", or the role when the lessons have neither,
/// as on the SMS answer page.
String shiftTitleText(Shift shift) {
  final classes = <String>[];
  final subjects = <String>[];
  for (final lesson in shift.lessons) {
    final className = lesson.className;
    if (className != null && !classes.contains(className)) {
      classes.add(className);
    }
    final subject = lesson.subject;
    if (subject != null && !subjects.contains(subjectText(subject))) {
      subjects.add(subjectText(subject));
    }
  }
  final subjectPart = switch (subjects.length) {
    0 => '',
    1 => subjects.single,
    _ =>
      '${subjects.sublist(0, subjects.length - 1).join(', ')} og ${subjects.last.toLowerCase()}',
  };
  final parts = [classes.join(', '), subjectPart].where((p) => p.isNotEmpty);
  return parts.isEmpty ? _roles[shift.role]! : parts.join(' · ');
}

/// "rom 204", or the rooms of the lessons, or null when none is set.
String? roomsText(Shift shift) {
  final rooms = <String>[];
  for (final lesson in shift.lessons) {
    final room = lesson.room;
    if (room != null && !rooms.contains(room)) rooms.add(room);
  }
  return rooms.isEmpty ? null : 'rom ${rooms.join(', ')}';
}

// Step 9B2: the profile, the preferences and the periods.

/// "man" for 1, as in ISO 8601.
String weekdayNumberShortText(int weekday) =>
    _weekdays[weekday - 1].substring(0, 3);

/// "14.06.2029".
String numericDateText(LocalDate date) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(date.day)}.${two(date.month)}.${date.year}';
}

/// "08:00".
String localTimeText(LocalTime time) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(time.hour)}:${two(time.minute)}';
}

/// "KN" for Kari Nes.
String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  if (parts.isEmpty) return '?';
  final first = parts.first[0];
  final last = parts.length > 1 ? parts.last[0] : '';
  return (first + last).toUpperCase();
}

/// "1 til 7", "5", or "1, 3 og 5": grades, with three or more in a row
/// joined into a run.
String gradesText(List<int> grades) {
  final sorted = [...grades]..sort();
  final parts = <String>[];
  var i = 0;
  while (i < sorted.length) {
    var j = i;
    while (j + 1 < sorted.length && sorted[j + 1] == sorted[j] + 1) {
      j++;
    }
    if (j - i >= 2) {
      parts.add('${sorted[i]} til ${sorted[j]}');
    } else {
      for (var k = i; k <= j; k++) {
        parts.add('${sorted[k]}');
      }
    }
    i = j + 1;
  }
  if (parts.length < 2) return parts.join();
  return '${parts.sublist(0, parts.length - 1).join(', ')} og ${parts.last}';
}

/// "Matematikk 1 til 7".
String teachingText(TeachingSubject subject) =>
    '${subjectText(subject.subject)} ${gradesText(subject.grades)}';

/// "Undervisning", "Assistent", "SFO".
String jobRoleText(Role role) => _roles[role]!;

/// The phone's midnight at the start of [date].
DateTime startOfLocalDay(LocalDate date) =>
    DateTime(date.year, date.month, date.day);

/// A period as the person reads it: "Tor 19. nov", "Tor 19. nov fra 10:15",
/// or "Tor 19. nov til fre 20. nov". [endsAt] is exclusive: a period that
/// ends at midnight ends the day before.
String periodText(DateTime startsAt, DateTime endsAt) {
  final start = startsAt.toLocal();
  final first = localDateOf(start);
  final lastInstant = endsAt.toLocal().subtract(const Duration(minutes: 1));
  final last = localDateOf(lastInstant);
  final fromMidnight = start.hour == 0 && start.minute == 0;
  final firstText =
      fromMidnight
          ? shortDateText(first)
          : '${shortDateText(first)} fra ${clockText(start)}';
  if (first == last) return firstText;
  final lastText = shortDateText(last);
  return '$firstText til ${lastText[0].toLowerCase()}${lastText.substring(1)}';
}
