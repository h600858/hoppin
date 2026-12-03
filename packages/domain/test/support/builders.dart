import 'package:domain/domain.dart';

// Small builders for tests: an offer, a shift and an assignment with sensible
// values for Thursday 19 November 2026 at Bjørkelia, 08:30 to 14:00 local
// (07:30 to 13:00 UTC). Override what the test is about.

Shift testShift({
  LocalDate? date,
  DateTime? startsAt,
  DateTime? endsAt,
  ShiftStatus status = ShiftStatus.offering,
  String? assignedSubstituteId,
  String schoolId = 'bjorkelia',
  Role role = Role.laerer,
  List<Lesson>? lessons,
  String? substituteNote,
}) {
  final start = startsAt ?? DateTime.utc(2026, 11, 19, 7, 30);
  final end = endsAt ?? DateTime.utc(2026, 11, 19, 13);
  return Shift(
    tenantId: 'fjellvik',
    schoolId: schoolId,
    absenceId: 'abs-eva',
    date: date ?? LocalDate(2026, 11, 19),
    startsAt: start,
    endsAt: end,
    role: role,
    lessons:
        lessons ??
        [
          Lesson(
            startsAt: start,
            endsAt: start.add(const Duration(minutes: 45)),
            className: '5A',
            subject: Subject.norsk,
            grade: 5,
            room: '204',
            timetableEntryId: 'tt-1',
          ),
        ],
    requiresFormalCompetence: false,
    substituteNote: substituteNote,
    status: status,
    deadlineAt: DateTime.utc(2026, 11, 19, 6),
    assignedSubstituteId: assignedSubstituteId,
    assignedAt:
        assignedSubstituteId == null ? null : DateTime.utc(2026, 11, 19, 5, 40),
    createdAt: DateTime.utc(2026, 11, 18, 20, 30),
  );
}

Doc<Offer> testOffer(
  String shiftId, {
  String id = '',
  String substituteId = 'sub-kari',
  OfferStatus status = OfferStatus.sent,
  DateTime? createdAt,
  DateTime? expiresAt,
  List<String> reasons = const ['Du har hatt 5A tolv ganger i høst.'],
}) => Doc(
  id.isEmpty ? '${shiftId}_$substituteId' : id,
  Offer(
    tenantId: 'fjellvik',
    schoolId: 'bjorkelia',
    shiftId: shiftId,
    substituteId: substituteId,
    decisionId: '${shiftId}_1',
    wave: 1,
    score: 72,
    reasons: reasons,
    channel: Channel.push,
    status: status,
    createdAt: createdAt ?? DateTime.utc(2026, 11, 18, 20, 32),
    sentAt:
        status == OfferStatus.queued ? null : DateTime.utc(2026, 11, 19, 5, 30),
    expiresAt: expiresAt ?? DateTime.utc(2026, 11, 19, 6),
    respondedAt: null,
  ),
);

Doc<Assignment> testAssignment(
  String shiftId, {
  String substituteId = 'sub-kari',
  DateTime? cancelledAt,
}) => Doc(
  '${shiftId}_${substituteId}_manual',
  Assignment(
    tenantId: 'fjellvik',
    schoolId: 'bjorkelia',
    shiftId: shiftId,
    substituteId: substituteId,
    offerId: null,
    source: AssignmentSource.manual,
    startsAt: DateTime.utc(2026, 11, 19, 7, 30),
    endsAt: DateTime.utc(2026, 11, 19, 13),
    confirmedAt: DateTime.utc(2026, 11, 19, 6, 5),
    cancelledAt: cancelledAt,
    attended: null,
    feedback: null,
  ),
);

/// One of Eva Fjeld's entries in the timetable: Thursday 08:30 to 09:15, 5A
/// norsk, valid from August.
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
