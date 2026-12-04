import '../shift_status.dart';

/// The four numbers at the top of the day in admin web (step 11B,
/// AdminOversikt.html).
class OverviewCounts {
  const OverviewCounts({
    required this.today,
    required this.coveredAutomatically,
    required this.sentOut,
    required this.needsYou,
  });

  /// «Oppdrag i dag»: every shift, except those no longer needed.
  final int today;

  /// «Dekket automatisk»: a substitute said yes in the app.
  final int coveredAutomatically;

  /// «Sendt ut nå»: being offered, or in the undo window.
  final int sentOut;

  /// «Trenger deg»: escalated.
  final int needsYou;

  @override
  bool operator ==(Object other) =>
      other is OverviewCounts &&
      other.today == today &&
      other.coveredAutomatically == coveredAutomatically &&
      other.sentOut == sentOut &&
      other.needsYou == needsYou;

  @override
  int get hashCode =>
      Object.hash(today, coveredAutomatically, sentOut, needsYou);

  @override
  String toString() =>
      'OverviewCounts(today: $today, coveredAutomatically: '
      '$coveredAutomatically, sentOut: $sentOut, needsYou: $needsYou)';
}

/// The four numbers from the statuses of the day's shifts.
///
///   today                 all, except withdrawn and cancelled
///   coveredAutomatically  confirmed and completed. Not manuallyAssigned:
///                         that is covered, but by the admin
///   sentOut               offering and claimed
///   needsYou              escalated
///
/// pending, manuallyAssigned and unfilled count in today and nowhere else.
///
/// Written by Eirik in step 11B. The tests in overview_counts_test.dart say
/// what it must do.
OverviewCounts overviewCounts(Iterable<ShiftStatus> statuses) {
  var today = 0;
  var coveredAutomatically = 0;
  var sentOut = 0;
  var needsYou = 0;
  for (final status in statuses) {
    switch (status) {
      case ShiftStatus.withdrawn || ShiftStatus.cancelled:
        continue;
      case ShiftStatus.confirmed || ShiftStatus.completed:
        coveredAutomatically++;
      case ShiftStatus.offering || ShiftStatus.claimed:
        sentOut++;
      case ShiftStatus.escalated:
        needsYou++;
      case ShiftStatus.pending ||
          ShiftStatus.manuallyAssigned ||
          ShiftStatus.unfilled:
    }
    today++;
  }

  return OverviewCounts(
    today: today,
    coveredAutomatically: coveredAutomatically,
    sentOut: sentOut,
    needsYou: needsYou,
  );
}
