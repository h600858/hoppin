import '../doc.dart';
import '../models/absence.dart';
import '../models/admin_task.dart';
import '../models/escalation.dart';
import '../models/offer.dart';
import '../models/school.dart';
import '../models/school_config.dart';
import '../models/shift.dart';
import '../models/shift_event.dart';
import '../models/staff.dart';
import '../models/substitute.dart';
import '../values/local_date.dart';

/// What admin web reads (step 11B, decisions/0021). Live: every stream sends
/// the current value at once, and again on every change. Every list is for
/// one school, as the rules require (firestore.rules.emulator.test.ts, «the
/// lists admin web reads»).
abstract interface class AdminData {
  Stream<School?> watchSchool(String schoolId);

  Stream<SchoolConfig?> watchConfig(String schoolId);

  /// The shifts on one local day.
  Stream<List<Doc<Shift>>> watchShiftsOn(String schoolId, LocalDate date);

  Stream<Doc<Shift>?> watchShift(String shiftId);

  /// The offers on one shift, all statuses.
  Stream<List<Doc<Offer>>> watchOffersOf(String schoolId, String shiftId);

  /// What happened to one shift, for the activity feed.
  Stream<List<Doc<ShiftEvent>>> watchEventsOf(String shiftId);

  Stream<Absence?> watchAbsence(String absenceId);

  /// Escalations not yet resolved.
  Stream<List<Doc<Escalation>>> watchOpenEscalations(String schoolId);

  Stream<Doc<Escalation>?> watchEscalation(String escalationId);

  /// Open tasks in the inbox, escalations included.
  Stream<List<Doc<AdminTask>>> watchOpenTasks(String schoolId);

  /// Everyone employed at the school, for names.
  Stream<List<Doc<Staff>>> watchStaff(String schoolId);

  /// The school's substitutes, for names and manual assignment.
  Stream<List<Doc<Substitute>>> watchSubstitutes(
    String tenantId,
    String schoolId,
  );
}
