import 'package:domain/domain.dart';
import 'package:test/test.dart';

// coverStatusOf (step 10B): the same groups as isNewlyCovered on the server.

void main() {
  test('covered: confirmed, completed and assigned by hand', () {
    for (final status in [
      ShiftStatus.confirmed,
      ShiftStatus.completed,
      ShiftStatus.manuallyAssigned,
    ]) {
      expect(coverStatusOf(status), CoverStatus.covered, reason: '$status');
    }
  });

  test('withdrawn: withdrawn and cancelled', () {
    expect(coverStatusOf(ShiftStatus.withdrawn), CoverStatus.withdrawn);
    expect(coverStatusOf(ShiftStatus.cancelled), CoverStatus.withdrawn);
  });

  test('waiting: everything else, also a yes that can still be undone', () {
    for (final status in [
      ShiftStatus.pending,
      ShiftStatus.offering,
      ShiftStatus.claimed,
      ShiftStatus.escalated,
      ShiftStatus.unfilled,
    ]) {
      expect(coverStatusOf(status), CoverStatus.waiting, reason: '$status');
    }
  });

  test('every status has an answer', () {
    for (final status in ShiftStatus.values) {
      expect(() => coverStatusOf(status), returnsNormally);
    }
  });
}
