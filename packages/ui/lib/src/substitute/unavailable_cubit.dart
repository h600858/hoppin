import 'package:domain/domain.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'formatting.dart';
import 'preferences_cubit.dart' show SaveStatus;

/// The quick choices on the screen.
enum UnavailableChoice { restOfToday, tomorrow, days }

/// The period for a choice, in the phone's time zone. Whole days run from
/// midnight to midnight; the end is exclusive, as on the server.
///
/// [first] and [last] are the days she picked, for [UnavailableChoice.days].
({DateTime startsAt, DateTime endsAt}) periodFor(
  UnavailableChoice choice,
  DateTime now, {
  LocalDate? first,
  LocalDate? last,
}) {
  final today = localDateOf(now);
  return switch (choice) {
    UnavailableChoice.restOfToday => (
      startsAt: now,
      endsAt: startOfLocalDay(addDays(today, 1)),
    ),
    UnavailableChoice.tomorrow => (
      startsAt: startOfLocalDay(addDays(today, 1)),
      endsAt: startOfLocalDay(addDays(today, 2)),
    ),
    UnavailableChoice.days => (
      startsAt: startOfLocalDay(first ?? today),
      endsAt: startOfLocalDay(addDays(last ?? first ?? today, 1)),
    ),
  };
}

class UnavailableState {
  const UnavailableState({
    required this.choice,
    required this.first,
    required this.last,
    required this.status,
    required this.refusal,
    required this.declined,
    required this.conflicts,
    required this.removing,
    required this.removeFailed,
  });

  final UnavailableChoice choice;

  /// The days she picked. Only for [UnavailableChoice.days].
  final LocalDate? first;
  final LocalDate? last;
  final SaveStatus status;
  final UnavailableRefusal? refusal;

  /// After saving: open offers declined for her, and shifts she already has.
  final int declined;
  final int conflicts;

  /// The period being removed.
  final String? removing;
  final bool removeFailed;

  /// Ready to save: the days are picked when she chose to pick days.
  bool get complete => choice != UnavailableChoice.days || first != null;

  UnavailableState copyWith({
    UnavailableChoice? choice,
    LocalDate? first,
    LocalDate? last,
    SaveStatus? status,
    UnavailableRefusal? refusal,
    int? declined,
    int? conflicts,
    String? removing,
    bool? removeFailed,
  }) => UnavailableState(
    choice: choice ?? this.choice,
    first: first ?? this.first,
    last: last ?? this.last,
    status: status ?? this.status,
    refusal: refusal,
    declined: declined ?? this.declined,
    conflicts: conflicts ?? this.conflicts,
    removing: removing,
    removeFailed: removeFailed ?? false,
  );
}

/// «Sett meg utilgjengelig» (step 9B2). A choice, one call to setUnavailable,
/// and what the server did: open offers in the period are declined for her,
/// and shifts she already has are left alone, so she must call the school.
/// Also removes a period she set herself.
class UnavailableCubit extends Cubit<UnavailableState> {
  UnavailableCubit({
    required SubstituteActions actions,
    DateTime Function()? clock,
  }) : _actions = actions,
       _clock = clock ?? DateTime.now,
       super(
         const UnavailableState(
           choice: UnavailableChoice.restOfToday,
           first: null,
           last: null,
           status: SaveStatus.editing,
           refusal: null,
           declined: 0,
           conflicts: 0,
           removing: null,
           removeFailed: false,
         ),
       );

  final SubstituteActions _actions;
  final DateTime Function() _clock;

  DateTime now() => _clock();

  void choose(UnavailableChoice choice) {
    if (state.status == SaveStatus.saving) return;
    emit(state.copyWith(choice: choice, status: SaveStatus.editing));
  }

  /// The days from the date picker. [last] may be the same as [first].
  void pickDays(LocalDate first, LocalDate last) {
    if (state.status == SaveStatus.saving) return;
    emit(
      state.copyWith(
        choice: UnavailableChoice.days,
        first: first,
        last: last,
        status: SaveStatus.editing,
      ),
    );
  }

  /// The period that would be saved now.
  ({DateTime startsAt, DateTime endsAt}) get period =>
      periodFor(state.choice, _clock(), first: state.first, last: state.last);

  Future<void> save() async {
    if (state.status == SaveStatus.saving || !state.complete) return;
    final (:startsAt, :endsAt) = period;
    emit(state.copyWith(status: SaveStatus.saving));
    try {
      final result = await _actions.setUnavailable(startsAt, endsAt);
      if (isClosed) return;
      final refusal = result.refusal;
      emit(
        refusal == null
            ? state.copyWith(
              status: SaveStatus.saved,
              declined: result.declinedOfferIds.length,
              conflicts: result.conflictingShiftIds.length,
            )
            : state.copyWith(status: SaveStatus.refused, refusal: refusal),
      );
    } on ActionFailure {
      if (!isClosed) emit(state.copyWith(status: SaveStatus.failed));
    }
  }

  /// Removes a period she set herself. The list follows Firestore.
  Future<void> remove(String availabilityId) async {
    if (state.removing != null) return;
    emit(state.copyWith(removing: availabilityId));
    var removed = false;
    try {
      removed = await _actions.removeUnavailable(availabilityId);
    } on ActionFailure {
      removed = false;
    }
    if (!isClosed) {
      emit(state.copyWith(removeFailed: !removed));
    }
  }
}
