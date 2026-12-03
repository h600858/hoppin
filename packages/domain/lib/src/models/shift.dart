import '../enums.dart';
import '../json/common_fields.dart';
import '../json/field_reader.dart';
import '../shift_status.dart';
import '../values/local_date.dart';

/// One shift to fill (oppdrag): what one substitute is asked to cover for one
/// absent person on one date in one role. The content is a list of lessons,
/// and [startsAt] and [endsAt] span from the first to the last
/// (decisions/0010). Collection: shifts.
class Shift {
  const Shift({
    required this.tenantId,
    required this.schoolId,
    required this.absenceId,
    required this.date,
    required this.startsAt,
    required this.endsAt,
    required this.role,
    required this.lessons,
    required this.requiresFormalCompetence,
    required this.substituteNote,
    required this.status,
    required this.deadlineAt,
    required this.assignedSubstituteId,
    required this.assignedAt,
    required this.createdAt,
  });

  factory Shift.fromMap(Map<Object?, Object?> map) => readObject(
    map,
    'Shift',
    (r) => Shift(
      tenantId: r.documentId('tenantId'),
      schoolId: r.documentId('schoolId'),
      absenceId: r.documentId('absenceId'),
      date: r.localDate('date'),
      startsAt: r.instant('startsAt'),
      endsAt: r.instant('endsAt'),
      role: r.enumValue('role', Role.values),
      lessons: r.list(
        'lessons',
        (value, label) => readObject(value, label, Lesson._read),
        minItems: 1,
        maxItems: 20,
      ),
      requiresFormalCompetence: r.boolean('requiresFormalCompetence'),
      substituteNote: r.stringOrNull('substituteNote', maxLength: 300),
      status: r.enumValue('status', ShiftStatus.values),
      deadlineAt: r.instantOrNull('deadlineAt'),
      assignedSubstituteId: r.documentIdOrNull('assignedSubstituteId'),
      assignedAt: r.instantOrNull('assignedAt'),
      createdAt: r.instant('createdAt'),
    ),
  );

  final String tenantId;
  final String schoolId;
  final String absenceId;
  final LocalDate date;

  /// Start of the first lesson.
  final DateTime startsAt;

  /// End of the last lesson.
  final DateTime endsAt;
  final Role role;

  /// The lessons and duties to cover, sorted by start.
  final List<Lesson> lessons;

  /// Set by an admin when the whole shift needs formal competence.
  final bool requiresFormalCompetence;

  /// The note from the person who is away, such as where the plan is. Shown
  /// in the app only, never in SMS or push (step 10A).
  final String? substituteNote;
  final ShiftStatus status;

  /// When the shift escalates to a person. Null until offering starts.
  final DateTime? deadlineAt;
  final String? assignedSubstituteId;
  final DateTime? assignedAt;
  final DateTime createdAt;

  Map<String, Object?> toMap() => {
    'tenantId': tenantId,
    'schoolId': schoolId,
    'absenceId': absenceId,
    'date': date.toString(),
    'startsAt': startsAt,
    'endsAt': endsAt,
    'role': role.value,
    'lessons': [for (final lesson in lessons) lesson.toMap()],
    'requiresFormalCompetence': requiresFormalCompetence,
    'substituteNote': substituteNote,
    'status': status.value,
    'deadlineAt': deadlineAt,
    'assignedSubstituteId': assignedSubstituteId,
    'assignedAt': assignedAt,
    'createdAt': createdAt,
  };
}

/// One lesson or duty in a shift. Copied from the timetable when the shift
/// is built, so a later timetable change does not change a shift that exists.
class Lesson {
  const Lesson({
    required this.startsAt,
    required this.endsAt,
    required this.className,
    required this.subject,
    required this.grade,
    required this.room,
    required this.timetableEntryId,
  });

  static Lesson _read(FieldReader r) => Lesson(
    startsAt: r.instant('startsAt'),
    endsAt: r.instant('endsAt'),
    className: r.classNameOrNull('className'),
    subject: r.enumOrNull('subject', Subject.values),
    grade: r.gradeOrNull('grade'),
    room: r.stringOrNull('room', maxLength: 40),
    timetableEntryId: r.documentIdOrNull('timetableEntryId'),
  );

  final DateTime startsAt;
  final DateTime endsAt;

  /// Null without a class, for example SFO.
  final String? className;
  final Subject? subject;
  final int? grade;
  final String? room;

  /// The timetable entry it came from. Null for a lesson an admin added.
  final String? timetableEntryId;

  Map<String, Object?> toMap() => {
    'startsAt': startsAt,
    'endsAt': endsAt,
    'className': className,
    'subject': subject?.value,
    'grade': grade,
    'room': room,
    'timetableEntryId': timetableEntryId,
  };
}
