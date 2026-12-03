import 'package:domain/domain.dart';

// Builders for the staff side (step 10B): Eva Fjeld (staff-5a) at Bjørkelia,
// her Thursday in the timetable, and an absence with its shifts. Times are
// local DateTimes, so the tests pass in every time zone.

Staff testStaff({String name = 'Eva Fjeld'}) => Staff(
  tenantId: 'fjellvik',
  schoolId: 'bjorkelia',
  name: name,
  role: Role.laerer,
  phone: '+4700000011',
  authUid: 'uid-staff-5a',
  classNames: const ['5A'],
  subjects: const [Subject.norsk, Subject.matematikk],
  isSchoolAdmin: false,
  active: true,
);

/// One entry in her timetable: Thursday 08:30 to 09:15, 5A norsk.
TimetableEntry testEntry({
  int weekday = 4,
  String start = '08:30',
  String end = '09:15',
  String? className = '5A',
  Subject? subject = Subject.norsk,
  LocalDate? validFrom,
  LocalDate? validTo,
  Role role = Role.laerer,
}) => TimetableEntry(
  tenantId: 'fjellvik',
  schoolId: 'bjorkelia',
  staffId: 'staff-5a',
  role: role,
  className: className,
  subject: subject,
  grade: className == null ? null : 5,
  weekday: weekday,
  startTime: LocalTime.parse(start),
  endTime: LocalTime.parse(end),
  room: className == null ? null : '204',
  validFrom: validFrom ?? LocalDate(2026, 8, 17),
  validTo: validTo,
);

/// Her Thursday from MeldFravaer.html: 08:30 5B matte, 09:15 5B norsk, 12:15
/// 6A engelsk.
List<TimetableEntry> testThursday() => [
  testEntry(className: '5B', subject: Subject.matematikk),
  testEntry(start: '09:15', end: '10:00', className: '5B'),
  testEntry(
    start: '12:15',
    end: '13:00',
    className: '6A',
    subject: Subject.engelsk,
  ),
];

/// An absence of hers: all of Thursday 19 November.
Doc<Absence> testAbsence({
  String id = 'abs-eva',
  DateTime? startsAt,
  DateTime? endsAt,
  AbsenceStatus status = AbsenceStatus.active,
  String? substituteNote,
}) => Doc(
  id,
  Absence(
    tenantId: 'fjellvik',
    schoolId: 'bjorkelia',
    staffId: 'staff-5a',
    startsAt: startsAt ?? DateTime(2026, 11, 19),
    endsAt: endsAt ?? DateTime(2026, 11, 20),
    comment: null,
    substituteNote: substituteNote,
    source: AbsenceSource.staff,
    status: status,
    reportedAt: DateTime.utc(2026, 11, 18, 20, 10),
    reportedBy: 'staff-5a',
  ),
);

/// A shift of an absence: one lesson on Thursday, local time.
Doc<Shift> testAbsenceShift({
  String absenceId = 'abs-eva',
  String id = 'abs-eva_2026-11-19_laerer',
  String start = '08:30',
  String end = '09:15',
  String className = '5B',
  Subject subject = Subject.matematikk,
  ShiftStatus status = ShiftStatus.offering,
  int day = 19,
}) {
  final startTime = LocalTime.parse(start);
  final endTime = LocalTime.parse(end);
  final startsAt = DateTime(2026, 11, day, startTime.hour, startTime.minute);
  final endsAt = DateTime(2026, 11, day, endTime.hour, endTime.minute);
  return Doc(
    id,
    Shift(
      tenantId: 'fjellvik',
      schoolId: 'bjorkelia',
      absenceId: absenceId,
      date: LocalDate(2026, 11, day),
      startsAt: startsAt,
      endsAt: endsAt,
      role: Role.laerer,
      lessons: [
        Lesson(
          startsAt: startsAt,
          endsAt: endsAt,
          className: className,
          subject: subject,
          grade: 5,
          room: '204',
          timetableEntryId: 'tt-$className-$start',
        ),
      ],
      requiresFormalCompetence: false,
      substituteNote: null,
      status: status,
      deadlineAt: null,
      assignedSubstituteId: null,
      assignedAt: null,
      createdAt: DateTime.utc(2026, 11, 18, 20, 10),
    ),
  );
}
