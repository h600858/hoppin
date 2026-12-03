import 'package:domain/domain.dart';

// Small builders for tests in ui and the apps, the same as in
// packages/domain/test/support/builders.dart: an offer, a shift and an
// assignment with sensible values for Thursday 19 November 2026 at
// Bjørkelia, 08:30 to 14:00 local (07:30 to 13:00 UTC). Override what the
// test is about.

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

School testSchool({String name = 'Bjørkelia skole'}) => School(
  tenantId: 'fjellvik',
  name: name,
  timeZone: 'Europe/Oslo',
  grades: const [1, 2, 3, 4, 5, 6, 7],
  escalationStaffIds: const ['staff-rektor'],
  sharesSubstitutePool: false,
  active: true,
);

/// Kari Nes from the Bjørkelia seed, as on sketch 04: maths and Norwegian
/// 1 to 7, science 1 to 4, SFO, Monday, Tuesday and Thursday.
Substitute testSubstitute({
  SubstitutePreferences? preferences,
  PoliceCertificate? policeCertificate,
  bool withPoliceCertificate = true,
  List<ClassBlock> classBlocks = const [],
}) => Substitute(
  tenantId: 'fjellvik',
  schoolIds: const ['bjorkelia'],
  name: 'Kari Nes',
  phone: '+4700000101',
  email: null,
  authUid: 'uid-kari',
  status: SubstituteStatus.active,
  roles: const [Role.laerer, Role.sfo],
  qualifications: Qualifications(
    teacherEducation: true,
    certificates: const [],
    teachingSubjects: const [
      TeachingSubject(
        subject: Subject.matematikk,
        grades: [1, 2, 3, 4, 5, 6, 7],
        level: 2,
      ),
      TeachingSubject(
        subject: Subject.norsk,
        grades: [1, 2, 3, 4, 5, 6, 7],
        level: 2,
      ),
      TeachingSubject(
        subject: Subject.naturfag,
        grades: [1, 2, 3, 4],
        level: 1,
      ),
    ],
    policeCertificate:
        withPoliceCertificate
            ? policeCertificate ??
                PoliceCertificate(
                  issuedOn: LocalDate(2026, 6, 14),
                  expiresOn: LocalDate(2029, 6, 14),
                )
            : null,
  ),
  preferences: preferences ?? testPreferences(),
  classBlocks: classBlocks,
);

SubstitutePreferences testPreferences({
  List<int> weekdays = const [1, 2, 4],
  String earliest = '08:00',
  String latest = '15:30',
  int maxDaysPerWeek = 3,
  List<int> preferredGrades = const [],
  NotificationChannel channel = NotificationChannel.push,
}) => SubstitutePreferences(
  weekdays: weekdays,
  earliestStart: LocalTime.parse(earliest),
  latestEnd: LocalTime.parse(latest),
  maxDaysPerWeek: maxDaysPerWeek,
  preferredGrades: preferredGrades,
  notificationChannel: channel,
);

/// 11 offers, 9 yes (82 %), 7 shifts the last 30 days, and the classes on
/// sketch 04.
SubstituteStats testStats() => SubstituteStats(
  tenantId: 'fjellvik',
  substituteId: 'sub-kari',
  computedAt: DateTime.utc(2026, 11, 19, 2),
  offersTotal: 11,
  offersAccepted: 9,
  offeredByWeekday: const [3, 3, 1, 3, 1, 0, 0],
  acceptedByWeekday: const [3, 2, 1, 2, 1, 0, 0],
  assignmentsTotal: 24,
  assignmentsLast30Days: 7,
  attendanceRate: 1,
  lateCancellationRate: 0,
  schoolRating: null,
  classVisits: [
    ClassVisits(
      schoolId: 'bjorkelia',
      className: '5B',
      dates: [
        LocalDate(2026, 10, 1),
        LocalDate(2026, 10, 8),
        LocalDate(2026, 11, 5),
      ],
    ),
    ClassVisits(
      schoolId: 'bjorkelia',
      className: '6A',
      dates: [LocalDate(2026, 10, 2), LocalDate(2026, 11, 6)],
    ),
    ClassVisits(
      schoolId: 'bjorkelia',
      className: '3C',
      dates: [LocalDate(2026, 11, 12)],
    ),
    const ClassVisits(schoolId: 'bjorkelia', className: '1A', dates: []),
  ],
  lastOfferedAt: DateTime.utc(2026, 11, 19, 5, 30),
);

/// A period of hers: Friday 20 November, the whole day (local).
Doc<Availability> testPeriod({
  String id = 'av-1',
  DateTime? startsAt,
  DateTime? endsAt,
  AvailabilitySource source = AvailabilitySource.substitute,
}) => Doc(
  id,
  Availability(
    tenantId: 'fjellvik',
    substituteId: 'sub-kari',
    kind: AvailabilityKind.unavailable,
    startsAt: startsAt ?? DateTime(2026, 11, 20),
    endsAt: endsAt ?? DateTime(2026, 11, 21),
    source: source,
    createdAt: DateTime.utc(2026, 11, 19, 5),
  ),
);

/// What myData gives for Kari: one of everything.
MyData testMyData() {
  final shift = MyShift(
    shiftId: 's1',
    schoolName: 'Bjørkelia skole',
    role: Role.laerer,
    startsAt: DateTime(2026, 11, 19, 8, 30),
    endsAt: DateTime(2026, 11, 19, 14),
    classNames: const ['5A'],
    subjects: const [Subject.norsk],
  );
  return MyData(
    profile: testSubstitute(
      classBlocks: [
        ClassBlock(
          schoolId: 'bjorkelia',
          className: '7B',
          reason: 'Nær familie i klassen.',
          since: LocalDate(2026, 9, 1),
        ),
      ],
    ),
    stats: testStats(),
    offers: [
      MyOffer(
        offerId: 's1_sub-kari',
        shift: shift,
        wave: 1,
        status: OfferStatus.accepted,
        sentAt: DateTime(2026, 11, 19, 6, 30),
        respondedAt: DateTime(2026, 11, 19, 6, 34),
        reasons: const ['Du har hatt 5A tolv ganger i høst.'],
      ),
    ],
    assignments: [
      MyAssignment(
        assignmentId: 's1_sub-kari',
        shift: shift,
        source: AssignmentSource.offer,
        confirmedAt: DateTime(2026, 11, 19, 6, 36),
        cancelledAt: null,
        attended: null,
      ),
    ],
    availability: [
      MyPeriod(
        availabilityId: 'av-1',
        kind: AvailabilityKind.unavailable,
        startsAt: DateTime(2026, 11, 20),
        endsAt: DateTime(2026, 11, 21),
        source: AvailabilitySource.substitute,
      ),
    ],
    messages: [
      MyMessage(
        kind: 'offer',
        channel: Channel.push,
        status: 'delivered',
        title: 'Vikar i dag 08:30',
        body: 'Bjørkelia skole, 5A norsk. Svar innen 07:00.',
        createdAt: DateTime(2026, 11, 19, 6, 30),
        deliveredAt: DateTime(2026, 11, 19, 6, 30),
      ),
    ],
    notAsked: [
      MyNotAsked(
        shift: MyShift(
          shiftId: 's2',
          schoolName: 'Bjørkelia skole',
          role: Role.laerer,
          startsAt: DateTime(2026, 11, 18, 8, 30),
          endsAt: DateTime(2026, 11, 18, 10),
          classNames: const ['3C'],
          subjects: const [Subject.matematikk],
        ),
        why: 'Er utenfor tidene du har oppgitt',
      ),
    ],
  );
}
