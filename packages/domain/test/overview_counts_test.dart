import 'package:domain/domain.dart';
import 'package:test/test.dart';

// overviewCounts (step 11B): the four numbers at the top of the day in admin
// web, as on AdminOversikt.html.

OverviewCounts counts({
  required int today,
  int covered = 0,
  int sentOut = 0,
  int needsYou = 0,
}) => OverviewCounts(
  today: today,
  coveredAutomatically: covered,
  sentOut: sentOut,
  needsYou: needsYou,
);

void main() {
  test('an empty day is all zero', () {
    expect(overviewCounts(const []), counts(today: 0));
  });

  test(
    'the day on the sketch: nine shifts, six covered, two out, one for you',
    () {
      final statuses = [
        ShiftStatus.escalated,
        ShiftStatus.offering,
        ShiftStatus.offering,
        ShiftStatus.confirmed,
        ShiftStatus.confirmed,
        ShiftStatus.confirmed,
        ShiftStatus.confirmed,
        ShiftStatus.completed,
        ShiftStatus.completed,
      ];
      expect(
        overviewCounts(statuses),
        counts(today: 9, covered: 6, sentOut: 2, needsYou: 1),
      );
    },
  );

  test('withdrawn and cancelled are not needed, and do not count at all', () {
    expect(
      overviewCounts([
        ShiftStatus.withdrawn,
        ShiftStatus.cancelled,
        ShiftStatus.offering,
      ]),
      counts(today: 1, sentOut: 1),
    );
  });

  test('the undo window is still sent out: the yes is not final', () {
    expect(overviewCounts([ShiftStatus.claimed]), counts(today: 1, sentOut: 1));
  });

  test('manually assigned is covered, but not automatically', () {
    expect(overviewCounts([ShiftStatus.manuallyAssigned]), counts(today: 1));
  });

  test('pending and unfilled count in today only', () {
    expect(
      overviewCounts([ShiftStatus.pending, ShiftStatus.unfilled]),
      counts(today: 2),
    );
  });

  test(
    'every status lands somewhere: today is never more than all of them',
    () {
      final all = ShiftStatus.values;
      final result = overviewCounts(all);
      expect(result.today, all.length - 2);
      expect(
        result.coveredAutomatically + result.sentOut + result.needsYou,
        lessThanOrEqualTo(result.today),
      );
    },
  );
}
