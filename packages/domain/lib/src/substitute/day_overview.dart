import '../doc.dart';
import '../models/assignment.dart';
import '../models/offer.dart';
import '../models/shift.dart';
import '../offer_status.dart';
import '../shift_status.dart';
import '../values/local_date.dart';

/// What "Dagen min" shows (step 9B, sketch 01). Pure: the cubit collects the
/// offers, shifts and assignments from Firestore, and this decides which rows
/// a day has, in which order, with which label.
///
/// Only her own offers and shifts, never other substitutes
/// (open-questions 4).
///
/// The day of a shift is its `date`, the school's local date, so a shift is
/// never shown on the wrong day when the phone is in another time zone.

/// What a row is, and the label it gets.
enum DayItemKind {
  /// Sent to her, not answered, still open: «Ledig nå».
  open,

  /// Hers: claimed, confirmed or assigned by an admin: «Ditt».
  mine,

  /// Someone else was first: «Tatt av en annen».
  taken,

  /// She said no, or undid a yes: «Du sa nei».
  declined,

  /// Ran out, or the shift is no longer needed: «Utløpt».
  closed,
}

class DayItem {
  const DayItem({
    required this.kind,
    required this.shiftId,
    required this.offerId,
    required this.shift,
    required this.schoolName,
    required this.deadline,
  });

  final DayItemKind kind;
  final String shiftId;

  /// Null for a shift an admin assigned by hand, without an offer.
  final String? offerId;
  final Shift shift;

  /// Empty until the school has been read.
  final String schoolName;

  /// When the offer closes. Only for [DayItemKind.open].
  final DateTime? deadline;
}

class DayInput {
  const DayInput({
    required this.substituteId,
    required this.day,
    required this.now,
    required this.offers,
    required this.shifts,
    required this.assignments,
    required this.schoolNames,
  });

  final String substituteId;

  /// The day to show.
  final LocalDate day;
  final DateTime now;

  /// Her offers that have been sent (SubstituteData.watchOffers).
  final List<Doc<Offer>> offers;

  /// The shifts of those offers and assignments, by ID. A missing shift is
  /// one she may no longer read, and its row is left out.
  final Map<String, Shift> shifts;
  final List<Doc<Assignment>> assignments;

  /// By school ID.
  final Map<String, String> schoolNames;
}

class DayOverview {
  const DayOverview({
    required this.items,
    required this.openCount,
    required this.nextDeadline,
    required this.nextOpenOfferId,
    required this.busyDays,
  });

  /// The rows for the chosen day, in time order.
  final List<DayItem> items;

  /// Open offers on any day, for the dark line at the bottom.
  final int openCount;

  /// The earliest deadline of the open offers, on any day.
  final DateTime? nextDeadline;
  final String? nextOpenOfferId;

  /// Days with an open offer or a shift of hers, for the dots in the week
  /// strip.
  final Set<LocalDate> busyDays;
}

/// Statuses where the shift has a substitute.
const _filled = {
  ShiftStatus.claimed,
  ShiftStatus.confirmed,
  ShiftStatus.completed,
  ShiftStatus.manuallyAssigned,
};

/// The order of rows that start at the same time: what needs an answer first.
const _kindOrder = [
  DayItemKind.open,
  DayItemKind.mine,
  DayItemKind.taken,
  DayItemKind.declined,
  DayItemKind.closed,
];

DayItemKind _kindOf(Offer offer, Shift shift, String me, DateTime now) {
  final mine =
      shift.assignedSubstituteId == me && _filled.contains(shift.status);
  switch (offer.status) {
    case OfferStatus.accepted:
      return mine ? DayItemKind.mine : DayItemKind.closed;
    case OfferStatus.declined:
    case OfferStatus.undone:
      return DayItemKind.declined;
    case OfferStatus.superseded:
      return DayItemKind.taken;
    case OfferStatus.sent:
      if (_filled.contains(shift.status)) {
        return mine ? DayItemKind.mine : DayItemKind.taken;
      }
      final open =
          shift.status == ShiftStatus.offering && now.isBefore(offer.expiresAt);
      return open ? DayItemKind.open : DayItemKind.closed;
    case OfferStatus.queued:
    case OfferStatus.expired:
    case OfferStatus.withdrawn:
      return DayItemKind.closed;
  }
}

DayOverview buildDayOverview(DayInput input) {
  // One row per shift. A shift can have more than one offer to her (a new
  // wave after an escalation), and an assignment too: the assignment wins,
  // then the newest offer.
  final rows = <String, DayItem>{};
  final offers = [...input.offers]
    ..sort((a, b) => a.data.createdAt.compareTo(b.data.createdAt));
  for (final offer in offers) {
    final shift = input.shifts[offer.data.shiftId];
    if (shift == null) continue;
    final kind = _kindOf(offer.data, shift, input.substituteId, input.now);
    rows[offer.data.shiftId] = DayItem(
      kind: kind,
      shiftId: offer.data.shiftId,
      offerId: offer.id,
      shift: shift,
      schoolName: input.schoolNames[shift.schoolId] ?? '',
      deadline: kind == DayItemKind.open ? offer.data.expiresAt : null,
    );
  }
  for (final assignment in input.assignments) {
    final shift = input.shifts[assignment.data.shiftId];
    if (shift == null || assignment.data.cancelledAt != null) continue;
    rows[assignment.data.shiftId] = DayItem(
      kind: DayItemKind.mine,
      shiftId: assignment.data.shiftId,
      offerId: assignment.data.offerId,
      shift: shift,
      schoolName: input.schoolNames[shift.schoolId] ?? '',
      deadline: null,
    );
  }

  final all = rows.values.toList();
  final open =
      all.where((r) => r.kind == DayItemKind.open).toList()
        ..sort((a, b) => a.deadline!.compareTo(b.deadline!));
  final items =
      all.where((r) => r.shift.date == input.day).toList()..sort((a, b) {
        final byStart = a.shift.startsAt.compareTo(b.shift.startsAt);
        if (byStart != 0) return byStart;
        final byKind = _kindOrder
            .indexOf(a.kind)
            .compareTo(_kindOrder.indexOf(b.kind));
        if (byKind != 0) return byKind;
        return a.shiftId.compareTo(b.shiftId);
      });

  return DayOverview(
    items: items,
    openCount: open.length,
    nextDeadline: open.isEmpty ? null : open.first.deadline,
    nextOpenOfferId: open.isEmpty ? null : open.first.offerId,
    busyDays: {
      for (final row in all)
        if (row.kind == DayItemKind.open || row.kind == DayItemKind.mine)
          row.shift.date,
    },
  );
}
