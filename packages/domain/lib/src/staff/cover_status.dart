import '../shift_status.dart';

/// What the person who is away sees for one shift (step 10B, Kvittering.html).
enum CoverStatus {
  /// A substitute has it, for sure: «Dekket».
  covered,

  /// Not yet: «Venter».
  waiting,

  /// Not needed any more: «Trukket».
  withdrawn,
}

/// The same groups as isNewlyCovered in functions/src/domain/covered.ts, so
/// the app and the push always agree (decisions/0019):
///
///   covered    confirmed, completed, manuallyAssigned. Not claimed: a yes
///              can be undone for two minutes.
///   withdrawn  withdrawn, cancelled
///   waiting    everything else: pending, offering, claimed, escalated,
///              unfilled
///
/// Written by Eirik in step 10B. The tests in cover_status_test.dart say what
/// it must do.
CoverStatus coverStatusOf(ShiftStatus status) => switch (status) {
  ShiftStatus.confirmed ||
  ShiftStatus.completed ||
  ShiftStatus.manuallyAssigned => CoverStatus.covered,
  ShiftStatus.withdrawn || ShiftStatus.cancelled => CoverStatus.withdrawn,
  _ => CoverStatus.waiting,
};
