import '../doc.dart';
import '../models/absence.dart';
import '../models/shift.dart';
import '../models/staff.dart';
import '../models/timetable_entry.dart';

/// What the staff app reads (step 10B). The Firestore implementation is
/// FirestoreStaffData in packages/data; tests use FakeStaffData from
/// package:ui/testing.dart.
///
/// Everything is hers only: the rules let a staff member read their own
/// absences, the shifts of those absences, and the timetable of their school.
abstract interface class StaffData {
  /// Her staff document: the name, and the school.
  Stream<Staff?> watchProfile(String staffId);

  /// Every absence she has reported or an admin made for her, newest first
  /// is not promised: sort where they are shown.
  Stream<List<Doc<Absence>>> watchAbsences(String staffId);

  /// The shifts built for one of her absences.
  Stream<List<Doc<Shift>>> watchShiftsOf(String absenceId);

  /// Her entries in the school's timetable. Read once: it changes a few
  /// times a year.
  Future<List<TimetableEntry>> timetable({
    required String tenantId,
    required String schoolId,
    required String staffId,
  });
}
