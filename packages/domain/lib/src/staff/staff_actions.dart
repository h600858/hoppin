import '../values/local_date.dart';
import '../values/local_time.dart';

/// What the staff app asks the server to do (step 10B, callables.json).
/// Throws ActionFailure when the call itself fails, as SubstituteActions.
abstract interface class StaffActions {
  /// reportAbsence. A refusal is an answer, not an error.
  Future<AbsenceReceipt> reportAbsence(AbsenceRequest request);

  /// withdrawAbsence: she is back after all.
  Future<void> withdrawAbsence(String absenceId);
}

/// ReportAbsenceRequest. Local dates and times in the school's time zone.
class AbsenceRequest {
  const AbsenceRequest({
    required this.date,
    required this.lastDate,
    required this.from,
    required this.to,
    required this.substituteNote,
    required this.idempotencyKey,
  });

  /// The first day.
  final LocalDate date;

  /// The last day, or null for one day.
  final LocalDate? lastDate;

  /// The start on the first day, or null for midnight.
  final LocalTime? from;

  /// The end on the last day, or null for the end of that day.
  final LocalTime? to;

  /// To the substitute. Shown in the app only, never in SMS or push.
  final String? substituteNote;
  final String idempotencyKey;

  Map<String, Object?> toMap() => {
    'date': date.toString(),
    'lastDate': lastDate?.toString(),
    'from': from?.toString(),
    'to': to?.toString(),
    'substituteNote': substituteNote,
    'idempotencyKey': idempotencyKey,
  };
}

/// AbsenceRefusal in callables.json.
enum AbsenceRefusal {
  endsBeforeStart('ends_before_start'),
  inThePast('in_the_past'),
  tooLong('too_long'),

  /// The note names her or says why she is away (rule 11).
  noteSensitive('note_sensitive');

  const AbsenceRefusal(this.value);

  final String value;
}

/// ReportAbsenceResponse: the receipt, or why not.
class AbsenceReceipt {
  const AbsenceReceipt({
    required this.refusal,
    required this.absenceId,
    required this.shiftIds,
    required this.firstDispatchAt,
  });

  /// Null when the absence was reported.
  final AbsenceRefusal? refusal;
  final String? absenceId;

  /// The shifts built from the timetable. Empty when nothing needs cover.
  final List<String> shiftIds;

  /// When the first requests to substitutes may go out. Null without shifts.
  final DateTime? firstDispatchAt;
}
