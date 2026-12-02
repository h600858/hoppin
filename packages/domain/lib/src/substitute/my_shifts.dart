import '../doc.dart';
import '../models/assignment.dart';
import '../models/offer.dart';
import '../models/shift.dart';
import '../offer_status.dart';
import '../shift_status.dart';
import '../values/local_date.dart';

/// What "Mine oppdrag" shows (step 9B2, MineOppdrag.html): the shifts that
/// are hers, coming and past. Pure, like buildDayOverview: the cubit
/// collects the data, this decides what is hers and how it is labelled.

/// The label on a shift of hers.
enum MyShiftStatus {
  /// She said yes and the undo window still runs: «Venter på bekreftelse».
  waiting,

  /// Confirmed, or assigned by an admin: «Bekreftet».
  confirmed,

  /// Over: «Fullført».
  done,
}

class MyShiftItem {
  const MyShiftItem({
    required this.shiftId,
    required this.offerId,
    required this.shift,
    required this.schoolName,
    required this.status,
  });

  final String shiftId;

  /// Null for a shift an admin assigned by hand, without an offer.
  final String? offerId;
  final Shift shift;

  /// Empty until the school has been read.
  final String schoolName;
  final MyShiftStatus status;
}

class MyShiftsInput {
  const MyShiftsInput({
    required this.substituteId,
    required this.today,
    required this.now,
    required this.offers,
    required this.shifts,
    required this.assignments,
    required this.schoolNames,
  });

  final String substituteId;

  /// Today on the phone, for "denne uka".
  final LocalDate today;
  final DateTime now;
  final List<Doc<Offer>> offers;

  /// By ID. A missing shift is one she may no longer read, and is left out.
  final Map<String, Shift> shifts;
  final List<Doc<Assignment>> assignments;

  /// By school ID.
  final Map<String, String> schoolNames;
}

class MyShifts {
  const MyShifts({
    required this.upcoming,
    required this.past,
    required this.thisWeek,
  });

  static const empty = MyShifts(upcoming: [], past: [], thisWeek: 0);

  /// Not over yet, the first one first.
  final List<MyShiftItem> upcoming;

  /// Over, within [myShiftsPastDays], the latest one first.
  final List<MyShiftItem> past;

  /// Her shifts Monday to Sunday this week, coming and past.
  final int thisWeek;
}

/// How far back "Tidligere" goes.
const myShiftsPastDays = 30;

/// Statuses where the shift has a substitute.
const _filled = {
  ShiftStatus.claimed,
  ShiftStatus.confirmed,
  ShiftStatus.completed,
  ShiftStatus.manuallyAssigned,
};

MyShifts buildMyShifts(MyShiftsInput input) {
  final me = input.substituteId;
  final items = <String, MyShiftItem>{};

  MyShiftItem item(String shiftId, String? offerId, Shift shift) => MyShiftItem(
    shiftId: shiftId,
    offerId: offerId,
    shift: shift,
    schoolName: input.schoolNames[shift.schoolId] ?? '',
    status:
        !shift.endsAt.isAfter(input.now)
            ? MyShiftStatus.done
            : shift.status == ShiftStatus.claimed
            ? MyShiftStatus.waiting
            : MyShiftStatus.confirmed,
  );

  // A yes not yet confirmed has no assignment: the shift says it is hers.
  for (final offer in input.offers) {
    if (offer.data.substituteId != me ||
        offer.data.status != OfferStatus.accepted) {
      continue;
    }
    final shift = input.shifts[offer.data.shiftId];
    if (shift == null ||
        shift.assignedSubstituteId != me ||
        !_filled.contains(shift.status)) {
      continue;
    }
    items[offer.data.shiftId] = item(offer.data.shiftId, offer.id, shift);
  }
  // The assignment wins. A cancelled one takes the shift away from her.
  for (final assignment in input.assignments) {
    final a = assignment.data;
    if (a.substituteId != me) continue;
    if (a.cancelledAt != null) {
      items.remove(a.shiftId);
      continue;
    }
    final shift = input.shifts[a.shiftId];
    if (shift == null ||
        shift.status == ShiftStatus.cancelled ||
        shift.status == ShiftStatus.withdrawn) {
      continue;
    }
    final offerId = a.offerId ?? items[a.shiftId]?.offerId;
    items[a.shiftId] = item(a.shiftId, offerId, shift);
  }

  final cutoff = input.now.subtract(const Duration(days: myShiftsPastDays));
  final upcoming =
      items.values.where((i) => i.status != MyShiftStatus.done).toList()
        ..sort(_byStart);
  final past =
      items.values
          .where(
            (i) =>
                i.status == MyShiftStatus.done &&
                i.shift.endsAt.isAfter(cutoff),
          )
          .toList()
        ..sort((a, b) => _byStart(b, a));

  final monday = _mondayOf(input.today);
  final sunday = _addDays(monday, 6);
  final thisWeek =
      items.values
          .where(
            (i) =>
                i.shift.date.compareTo(monday) >= 0 &&
                i.shift.date.compareTo(sunday) <= 0,
          )
          .length;

  return MyShifts(upcoming: upcoming, past: past, thisWeek: thisWeek);
}

int _byStart(MyShiftItem a, MyShiftItem b) {
  final byStart = a.shift.startsAt.compareTo(b.shift.startsAt);
  return byStart != 0 ? byStart : a.shiftId.compareTo(b.shiftId);
}

LocalDate _addDays(LocalDate date, int days) {
  final moved = DateTime.utc(date.year, date.month, date.day + days);
  return LocalDate(moved.year, moved.month, moved.day);
}

LocalDate _mondayOf(LocalDate date) {
  final weekday = DateTime.utc(date.year, date.month, date.day).weekday;
  return _addDays(date, 1 - weekday);
}
