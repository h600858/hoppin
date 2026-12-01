import '../json/common_fields.dart';
import '../json/field_reader.dart';
import '../values/local_date.dart';

/// History the system computes for matching (plan 7.3). Collection:
/// substituteStats, document ID is the substitute ID. Only the substitute
/// herself reads it in the app (innsyn). Never written by clients.
class SubstituteStats {
  const SubstituteStats({
    required this.tenantId,
    required this.substituteId,
    required this.computedAt,
    required this.offersTotal,
    required this.offersAccepted,
    required this.offeredByWeekday,
    required this.acceptedByWeekday,
    required this.assignmentsTotal,
    required this.assignmentsLast30Days,
    required this.attendanceRate,
    required this.lateCancellationRate,
    required this.schoolRating,
    required this.classVisits,
    required this.lastOfferedAt,
  });

  factory SubstituteStats.fromMap(Map<Object?, Object?> map) => readObject(
    map,
    'SubstituteStats',
    (r) => SubstituteStats(
      tenantId: r.documentId('tenantId'),
      substituteId: r.documentId('substituteId'),
      computedAt: r.instant('computedAt'),
      offersTotal: r.integer('offersTotal', min: 0),
      offersAccepted: r.integer('offersAccepted', min: 0),
      offeredByWeekday: r.list(
        'offeredByWeekday',
        (value, label) => readInt(value, label, min: 0),
        minItems: 7,
        maxItems: 7,
      ),
      acceptedByWeekday: r.list(
        'acceptedByWeekday',
        (value, label) => readInt(value, label, min: 0),
        minItems: 7,
        maxItems: 7,
      ),
      assignmentsTotal: r.integer('assignmentsTotal', min: 0),
      assignmentsLast30Days: r.integer('assignmentsLast30Days', min: 0),
      attendanceRate: r.numberOrNull('attendanceRate', min: 0, max: 1),
      lateCancellationRate: r.numberOrNull(
        'lateCancellationRate',
        min: 0,
        max: 1,
      ),
      schoolRating: r.numberOrNull('schoolRating', min: 0, max: 5),
      classVisits: r.list(
        'classVisits',
        (value, label) => readObject(value, label, ClassVisits._read),
      ),
      lastOfferedAt: r.instantOrNull('lastOfferedAt'),
    ),
  );

  final String tenantId;
  final String substituteId;
  final DateTime computedAt;
  final int offersTotal;
  final int offersAccepted;

  /// Monday first.
  final List<int> offeredByWeekday;
  final List<int> acceptedByWeekday;
  final int assignmentsTotal;
  final int assignmentsLast30Days;
  final double? attendanceRate;
  final double? lateCancellationRate;
  final double? schoolRating;
  final List<ClassVisits> classVisits;
  final DateTime? lastOfferedAt;

  Map<String, Object?> toMap() => {
    'tenantId': tenantId,
    'substituteId': substituteId,
    'computedAt': computedAt,
    'offersTotal': offersTotal,
    'offersAccepted': offersAccepted,
    'offeredByWeekday': offeredByWeekday,
    'acceptedByWeekday': acceptedByWeekday,
    'assignmentsTotal': assignmentsTotal,
    'assignmentsLast30Days': assignmentsLast30Days,
    'attendanceRate': attendanceRate,
    'lateCancellationRate': lateCancellationRate,
    'schoolRating': schoolRating,
    'classVisits': [for (final visits in classVisits) visits.toMap()],
    'lastOfferedAt': lastOfferedAt,
  };
}

/// Dates of earlier assignments in one class.
class ClassVisits {
  const ClassVisits({
    required this.schoolId,
    required this.className,
    required this.dates,
  });

  static ClassVisits _read(FieldReader r) => ClassVisits(
    schoolId: r.documentId('schoolId'),
    className: r.className('className'),
    dates: r.list(
      'dates',
      (value, label) => LocalDate.parse(readString(value, label)),
    ),
  );

  final String schoolId;
  final String className;
  final List<LocalDate> dates;

  Map<String, Object?> toMap() => {
    'schoolId': schoolId,
    'className': className,
    'dates': [for (final date in dates) date.toString()],
  };
}
