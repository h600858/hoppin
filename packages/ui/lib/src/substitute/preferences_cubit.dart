import 'package:domain/domain.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Where saving stands.
enum SaveStatus { editing, saving, saved, refused, failed }

class PreferencesState {
  const PreferencesState({
    required this.draft,
    required this.status,
    required this.refusal,
  });

  /// What she has chosen so far. Saved only when she presses Lagre.
  final SubstitutePreferences draft;
  final SaveStatus status;

  /// Why the server said no. Only in [SaveStatus.refused].
  final PreferencesRefusal? refusal;

  PreferencesState copyWith({
    SubstitutePreferences? draft,
    SaveStatus? status,
    PreferencesRefusal? refusal,
  }) => PreferencesState(
    draft: draft ?? this.draft,
    status: status ?? this.status,
    refusal: refusal,
  );
}

/// «Når jeg vil jobbe» (step 9B2): a draft of her preferences, and one call
/// to updatePreferences when she saves. The server checks the draft against
/// the schema and the rules, and the screen shows its refusal as text.
///
/// The draft is checked here too, so the most common mistakes are caught
/// before anything is sent, with the same refusals as the server's.
class PreferencesCubit extends Cubit<PreferencesState> {
  PreferencesCubit({
    required SubstituteActions actions,
    required SubstitutePreferences current,
  }) : _actions = actions,
       super(
         PreferencesState(
           draft: current,
           status: SaveStatus.editing,
           refusal: null,
         ),
       );

  final SubstituteActions _actions;

  void toggleWeekday(int weekday) {
    final days = {...state.draft.weekdays};
    if (!days.remove(weekday)) days.add(weekday);
    _change(weekdays: days.toList()..sort());
  }

  void toggleGrade(int grade) {
    final grades = {...state.draft.preferredGrades};
    if (!grades.remove(grade)) grades.add(grade);
    _change(preferredGrades: grades.toList()..sort());
  }

  void setEarliest(LocalTime time) => _change(earliestStart: time);

  void setLatest(LocalTime time) => _change(latestEnd: time);

  void setMaxDays(int days) => _change(maxDaysPerWeek: days);

  void setChannel(NotificationChannel channel) =>
      _change(notificationChannel: channel);

  void _change({
    List<int>? weekdays,
    LocalTime? earliestStart,
    LocalTime? latestEnd,
    int? maxDaysPerWeek,
    List<int>? preferredGrades,
    NotificationChannel? notificationChannel,
  }) {
    if (state.status == SaveStatus.saving) return;
    final d = state.draft;
    emit(
      state.copyWith(
        status: SaveStatus.editing,
        draft: SubstitutePreferences(
          weekdays: weekdays ?? d.weekdays,
          earliestStart: earliestStart ?? d.earliestStart,
          latestEnd: latestEnd ?? d.latestEnd,
          maxDaysPerWeek: maxDaysPerWeek ?? d.maxDaysPerWeek,
          preferredGrades: preferredGrades ?? d.preferredGrades,
          notificationChannel: notificationChannel ?? d.notificationChannel,
        ),
      ),
    );
  }

  /// The refusal the server would give, or null.
  static PreferencesRefusal? check(SubstitutePreferences draft) {
    if (draft.weekdays.isEmpty) return PreferencesRefusal.noWeekdays;
    if (draft.earliestStart.compareTo(draft.latestEnd) >= 0) {
      return PreferencesRefusal.earliestAfterLatest;
    }
    return null;
  }

  Future<void> save() async {
    if (state.status == SaveStatus.saving) return;
    final draft = state.draft;
    final local = check(draft);
    if (local != null) {
      emit(state.copyWith(status: SaveStatus.refused, refusal: local));
      return;
    }
    emit(state.copyWith(status: SaveStatus.saving));
    try {
      final refusal = await _actions.updatePreferences(draft);
      if (isClosed) return;
      emit(
        refusal == null
            ? state.copyWith(status: SaveStatus.saved)
            : state.copyWith(status: SaveStatus.refused, refusal: refusal),
      );
    } on ActionFailure {
      if (!isClosed) emit(state.copyWith(status: SaveStatus.failed));
    }
  }
}
