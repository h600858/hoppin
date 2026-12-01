import '../doc.dart';
import '../models/assignment.dart';
import '../models/availability.dart';
import '../models/offer.dart';
import '../models/school.dart';
import '../models/shift.dart';
import '../models/substitute.dart';
import '../models/substitute_stats.dart';

/// What the substitute app reads, as live streams from Firestore (step 9).
/// A change on the server, such as someone else taking a shift, shows up on
/// the screen at once. The Firebase implementation is
/// FirestoreSubstituteData in packages/data; tests use
/// FakeSubstituteData from package:ui/testing.dart.
///
/// The Firestore rules decide what is readable: her own offers once sent,
/// shifts she has an offer on or has, her own assignments, availability,
/// profile and stats (open-questions 4).
abstract interface class SubstituteData {
  /// Her offers that have been sent, in any status after that. Queued offers
  /// are never shown: they have not gone out yet.
  Stream<List<Doc<Offer>>> watchOffers(String substituteId);

  /// One shift. Null when it does not exist, or she may not read it.
  Stream<Doc<Shift>?> watchShift(String shiftId);

  Stream<List<Doc<Assignment>>> watchAssignments(String substituteId);

  Stream<List<Doc<Availability>>> watchAvailability(String substituteId);

  Stream<Substitute?> watchProfile(String substituteId);

  /// Null for a new substitute without history.
  Stream<SubstituteStats?> watchStats(String substituteId);

  Stream<School?> watchSchool(String schoolId);
}
