import '../enums.dart';
import '../json/common_fields.dart';
import '../json/field_reader.dart';
import '../models/substitute.dart';
import '../models/substitute_stats.dart';
import '../offer_status.dart';

/// Everything the system stores about the substitute: the answer from the
/// myData callable (MyDataResponse in callables.json), for her right of
/// access (plan 10). Read only, nothing here is written back.
class MyData {
  const MyData({
    required this.profile,
    required this.stats,
    required this.offers,
    required this.assignments,
    required this.availability,
    required this.messages,
    required this.notAsked,
  });

  factory MyData.fromMap(Map<Object?, Object?> map) => readObject(
    map,
    'MyData',
    (r) => MyData(
      profile: r.value(
        'profile',
        (value, label) => Substitute.fromMap(_mapOf(value, label)),
      ),
      stats: r.valueOrNull(
        'stats',
        (value, label) => SubstituteStats.fromMap(_mapOf(value, label)),
      ),
      offers: r.list(
        'offers',
        (value, label) => readObject(value, label, MyOffer._read),
        maxItems: 100,
      ),
      assignments: r.list(
        'assignments',
        (value, label) => readObject(value, label, MyAssignment._read),
        maxItems: 100,
      ),
      availability: r.list(
        'availability',
        (value, label) => readObject(value, label, MyPeriod._read),
      ),
      messages: r.list(
        'messages',
        (value, label) => readObject(value, label, MyMessage._read),
        maxItems: 100,
      ),
      notAsked: r.list(
        'notAsked',
        (value, label) => readObject(value, label, MyNotAsked._read),
        maxItems: 50,
      ),
    ),
  );

  final Substitute profile;
  final SubstituteStats? stats;
  final List<MyOffer> offers;
  final List<MyAssignment> assignments;
  final List<MyPeriod> availability;
  final List<MyMessage> messages;

  /// Recent shifts she was considered for but not asked, newest first.
  final List<MyNotAsked> notAsked;
}

Map<Object?, Object?> _mapOf(Object? value, String label) =>
    value is Map
        ? value.cast<Object?, Object?>()
        : throw FormatException('$label: forventet et objekt', value);

/// A shift as the substitute may see it: when, where and what. Never who is
/// away.
class MyShift {
  const MyShift({
    required this.shiftId,
    required this.schoolName,
    required this.role,
    required this.startsAt,
    required this.endsAt,
    required this.classNames,
    required this.subjects,
  });

  static MyShift _read(FieldReader r) => MyShift(
    shiftId: r.documentId('shiftId'),
    schoolName: r.string('schoolName', maxLength: 120),
    role: r.enumValue('role', Role.values),
    startsAt: r.instant('startsAt'),
    endsAt: r.instant('endsAt'),
    classNames: r.list('classNames', readClassName, unique: true),
    subjects: r.list('subjects', readSubject, unique: true),
  );

  final String shiftId;
  final String schoolName;
  final Role role;
  final DateTime startsAt;
  final DateTime endsAt;
  final List<String> classNames;
  final List<Subject> subjects;
}

class MyOffer {
  const MyOffer({
    required this.offerId,
    required this.shift,
    required this.wave,
    required this.status,
    required this.sentAt,
    required this.respondedAt,
    required this.reasons,
  });

  static MyOffer _read(FieldReader r) => MyOffer(
    offerId: r.documentId('offerId'),
    shift: r.object('shift', MyShift._read),
    wave: r.integer('wave', min: 1),
    status: r.enumValue('status', OfferStatus.values),
    sentAt: r.instantOrNull('sentAt'),
    respondedAt: r.instantOrNull('respondedAt'),
    reasons: r.list(
      'reasons',
      (value, label) => readString(value, label, maxLength: 200),
      maxItems: 5,
    ),
  );

  final String offerId;
  final MyShift shift;
  final int wave;
  final OfferStatus status;
  final DateTime? sentAt;
  final DateTime? respondedAt;
  final List<String> reasons;
}

class MyAssignment {
  const MyAssignment({
    required this.assignmentId,
    required this.shift,
    required this.source,
    required this.confirmedAt,
    required this.cancelledAt,
    required this.attended,
  });

  static MyAssignment _read(FieldReader r) => MyAssignment(
    assignmentId: r.documentId('assignmentId'),
    shift: r.object('shift', MyShift._read),
    source: r.enumValue('source', AssignmentSource.values),
    confirmedAt: r.instant('confirmedAt'),
    cancelledAt: r.instantOrNull('cancelledAt'),
    attended: r.booleanOrNull('attended'),
  );

  final String assignmentId;
  final MyShift shift;
  final AssignmentSource source;
  final DateTime confirmedAt;
  final DateTime? cancelledAt;
  final bool? attended;
}

class MyPeriod {
  const MyPeriod({
    required this.availabilityId,
    required this.kind,
    required this.startsAt,
    required this.endsAt,
    required this.source,
  });

  static MyPeriod _read(FieldReader r) => MyPeriod(
    availabilityId: r.documentId('availabilityId'),
    kind: r.enumValue('kind', AvailabilityKind.values),
    startsAt: r.instant('startsAt'),
    endsAt: r.instant('endsAt'),
    source: r.enumValue('source', AvailabilitySource.values),
  );

  final String availabilityId;
  final AvailabilityKind kind;
  final DateTime startsAt;
  final DateTime endsAt;
  final AvailabilitySource source;
}

/// One message sent to her, with what became of it.
class MyMessage {
  const MyMessage({
    required this.kind,
    required this.channel,
    required this.status,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.deliveredAt,
  });

  static MyMessage _read(FieldReader r) => MyMessage(
    kind: r.string('kind', maxLength: 40),
    channel: r.enumValue('channel', Channel.values),
    status: r.string('status', maxLength: 40),
    title: r.stringOrNull('title', maxLength: 100),
    body: r.string('body', maxLength: 500),
    createdAt: r.instant('createdAt'),
    deliveredAt: r.instantOrNull('deliveredAt'),
  );

  /// offer, offer_closed, escalation, assigned or covered.
  final String kind;
  final Channel channel;

  /// pending, logged, blocked, sent, delivered or failed.
  final String status;
  final String? title;
  final String body;
  final DateTime createdAt;
  final DateTime? deliveredAt;
}

class MyNotAsked {
  const MyNotAsked({required this.shift, required this.why});

  static MyNotAsked _read(FieldReader r) => MyNotAsked(
    shift: r.object('shift', MyShift._read),
    why: r.string('why', maxLength: 200),
  );

  final MyShift shift;

  /// One sentence: "Er opptatt i tidsrommet", "Andre passet bedre i den runden".
  final String why;
}
