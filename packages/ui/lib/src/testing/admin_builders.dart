import 'package:domain/domain.dart';

import 'substitute_builders.dart';

// Builders for admin web tests (step 11B): Thursday 19 November 2026 at
// Bjørkelia, in local time, so the texts do not depend on the time zone the
// tests run in. Rita Rektorsen is admin; Eva Fjeld (5A) is away.

DateTime _at(String clock, {int day = 19}) {
  final parts = clock.split(':');
  return DateTime(2026, 11, day, int.parse(parts[0]), int.parse(parts[1]));
}

Doc<Staff> testStaffMember(
  String id,
  String name, {
  bool admin = false,
  bool active = true,
}) => Doc(
  id,
  Staff(
    tenantId: 'fjellvik',
    schoolId: 'bjorkelia',
    name: name,
    role: Role.laerer,
    phone: '+47000000${id.hashCode.abs() % 90 + 10}',
    authUid: null,
    classNames: const [],
    subjects: const [],
    isSchoolAdmin: admin,
    active: active,
  ),
);

/// Rita (admin), Eva (away) and Lise.
List<Doc<Staff>> testSchoolStaff() => [
  testStaffMember('staff-rektor', 'Rita Rektorsen', admin: true),
  testStaffMember('staff-5a', 'Eva Fjeld'),
  testStaffMember('staff-lise', 'Lise Tveit'),
];

Doc<Substitute> testSubstituteDoc(
  String id,
  String name, {
  SubstituteStatus status = SubstituteStatus.active,
}) {
  final kari = testSubstitute();
  return Doc(
    id,
    Substitute(
      tenantId: kari.tenantId,
      schoolIds: kari.schoolIds,
      name: name,
      phone: kari.phone,
      email: null,
      authUid: null,
      status: status,
      roles: kari.roles,
      qualifications: kari.qualifications,
      preferences: kari.preferences,
      classBlocks: const [],
    ),
  );
}

/// Kari, Per, Sofie and Jonas.
List<Doc<Substitute>> testSchoolSubstitutes() => [
  testSubstituteDoc('sub-kari', 'Kari Nes'),
  testSubstituteDoc('sub-per', 'Per Lunde'),
  testSubstituteDoc('sub-sofie', 'Sofie Berg'),
  testSubstituteDoc('sub-jonas', 'Jonas Haugen'),
];

/// A shift on Thursday, local times.
Doc<Shift> testDayShift(
  String id, {
  String start = '08:30',
  String end = '10:00',
  String className = '7B',
  Subject subject = Subject.matematikk,
  ShiftStatus status = ShiftStatus.offering,
  String absenceId = 'abs-eva',
  String? assignedSubstituteId,
  String? assignedAt,
  String? deadline = '07:22',
  int day = 19,
}) {
  final startsAt = _at(start, day: day);
  final endsAt = _at(end, day: day);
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
          grade: int.tryParse(className.substring(0, 1)),
          room: null,
          timetableEntryId: 'tt-$id',
        ),
      ],
      requiresFormalCompetence: false,
      substituteNote: null,
      status: status,
      deadlineAt: deadline == null ? null : _at(deadline, day: day),
      assignedSubstituteId: assignedSubstituteId,
      assignedAt: assignedAt == null ? null : _at(assignedAt, day: day),
      createdAt: _at('06:52', day: day),
    ),
  );
}

/// Eva's absence, reported Thursday at 06:52.
Absence testDayAbsence({
  String staffId = 'staff-5a',
  String reportedAt = '06:52',
  AbsenceSource source = AbsenceSource.staff,
}) => Absence(
  tenantId: 'fjellvik',
  schoolId: 'bjorkelia',
  staffId: staffId,
  startsAt: DateTime(2026, 11, 19),
  endsAt: DateTime(2026, 11, 20),
  comment: null,
  substituteNote: null,
  source: source,
  status: AbsenceStatus.active,
  reportedAt: _at(reportedAt),
  reportedBy: staffId,
);

/// An offer that went out, for the count and the feed.
Doc<Offer> testSentOffer(
  String shiftId,
  String substituteId, {
  int wave = 1,
  OfferStatus status = OfferStatus.sent,
  String sentAt = '06:52',
  String? respondedAt,
}) => Doc(
  '${shiftId}_$substituteId',
  Offer(
    tenantId: 'fjellvik',
    schoolId: 'bjorkelia',
    shiftId: shiftId,
    substituteId: substituteId,
    decisionId: '${shiftId}_$wave',
    wave: wave,
    score: 70,
    reasons: const [],
    channel: Channel.push,
    status: status,
    createdAt: _at(sentAt),
    sentAt: status == OfferStatus.queued ? null : _at(sentAt),
    expiresAt: _at('07:22'),
    respondedAt: respondedAt == null ? null : _at(respondedAt),
  ),
);

Doc<ShiftEvent> testEvent(
  String shiftId,
  ShiftStatus? from,
  ShiftStatus to,
  String at, {
  ShiftEventActor actor = ShiftEventActor.system,
  String? actorId,
}) => Doc(
  '$shiftId-$at-${to.value}',
  ShiftEvent(
    tenantId: 'fjellvik',
    schoolId: 'bjorkelia',
    shiftId: shiftId,
    from: from,
    to: to,
    at: _at(at),
    actor: actor,
    actorId: actorId,
    offerId: null,
    cause: 'test',
  ),
);

/// The escalation on AdminEskalering.html: six asked in two waves, three
/// suggestions, Lise free.
Doc<Escalation> testEscalation({
  String id = 'shift-7b_2',
  String shiftId = 'shift-7b',
  String schoolId = 'bjorkelia',
  DateTime? resolvedAt,
  EscalationResolution? resolution,
}) => Doc(
  id,
  Escalation(
    tenantId: 'fjellvik',
    schoolId: schoolId,
    shiftId: shiftId,
    decisionId: id,
    notifiedStaffIds: const ['staff-rektor'],
    asked: [
      EscalationAsked(
        substituteId: 'sub-kari',
        wave: 1,
        sentAt: _at('06:52'),
        answer: EscalationAnswer.declined,
        respondedAt: _at('06:58'),
      ),
      EscalationAsked(
        substituteId: 'sub-per',
        wave: 1,
        sentAt: _at('06:52'),
        answer: EscalationAnswer.noAnswer,
        respondedAt: null,
      ),
      EscalationAsked(
        substituteId: 'sub-ola',
        wave: 2,
        sentAt: _at('07:07'),
        answer: EscalationAnswer.noAnswer,
        respondedAt: null,
      ),
    ],
    suggestions: const [
      EscalationSuggestion(
        substituteId: 'sub-sofie',
        rank: 1,
        score: 82,
        reason: 'Har hatt 7B ni ganger i vår, men svarer sjelden før kl. 08.',
      ),
      EscalationSuggestion(
        substituteId: 'sub-jonas',
        rank: 2,
        score: 76,
        reason: 'Lærerutdannet med matematikk 5 til 10.',
      ),
    ],
    alternatives: const [
      InternalAlternative(
        staffId: 'staff-lise',
        freeLessons: 2,
        allLessons: true,
      ),
    ],
    createdAt: _at('07:22'),
    resolvedAt: resolvedAt,
    resolvedBy: resolvedAt == null ? null : 'staff-rektor',
    resolution: resolution,
  ),
);

Doc<AdminTask> testTask(
  String id, {
  AdminTaskKind kind = AdminTaskKind.longAbsence,
  String? substituteId,
  String? escalationId,
}) => Doc(
  id,
  AdminTask(
    tenantId: 'fjellvik',
    schoolId: 'bjorkelia',
    kind: kind,
    status: AdminTaskStatus.open,
    absenceId: null,
    shiftId: null,
    staffId: null,
    substituteId: substituteId,
    escalationId: escalationId,
    createdAt: _at('06:00'),
    resolvedAt: null,
    resolvedBy: null,
  ),
);

/// Bjørkelia's config, version 3, everything on.
SchoolConfig testSchoolConfig({bool dispatchEnabled = true, int version = 3}) {
  WaveRule rule(int minutes, int size) => WaveRule(
    minMinutesBeforeStart: minutes,
    waveSize: size,
    intervalMinutes: 10,
    deadlineMinutes: 30,
    batchWindowSeconds: 60,
  );
  return SchoolConfig(
    tenantId: 'fjellvik',
    schoolId: 'bjorkelia',
    version: version,
    updatedAt: DateTime.utc(2026, 11, 1),
    updatedBy: 'staff-rektor',
    dispatchEnabled: dispatchEnabled,
    weights: const ScoreWeights(
      subjectMatch: 0.25,
      classFamiliarity: 0.2,
      acceptLikelihood: 0.2,
      reliability: 0.15,
      fairness: 0.1,
      preferenceMatch: 0.05,
      proximity: 0.05,
    ),
    filters: const HardFilters(
      roleMatch: true,
      timeCollision: true,
      classBlocks: true,
      workingTimeLimits: true,
      alreadyAsked: true,
      formalCompetenceSubjects: [],
      formalCompetence: FormalCompetenceRule(
        requireTeacherEducation: true,
        minLevel: 2,
      ),
      maxOpenOffersPerSubstitute: 3,
    ),
    waves: WaveTable(
      calm: rule(1440, 3),
      normal: rule(240, 4),
      urgent: rule(60, 6),
      critical: rule(0, 10),
    ),
    quietHours: QuietHours(
      start: LocalTime(21, 0),
      end: LocalTime(6, 30),
      allowCritical: true,
    ),
    undoWindowSeconds: 120,
    smsFallbackDelaySeconds: 120,
    maxSmsPerDay: 200,
  );
}
