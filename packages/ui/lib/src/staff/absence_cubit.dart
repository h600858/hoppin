import 'dart:async';

import 'package:domain/domain.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'staff_home_cubit.dart' show AbsenceItem;

sealed class AbsenceState {
  const AbsenceState();
}

final class AbsenceLoading extends AbsenceState {
  const AbsenceLoading();
}

/// Not among her absences.
final class AbsenceNotFound extends AbsenceState {
  const AbsenceNotFound();
}

final class AbsenceReady extends AbsenceState {
  const AbsenceReady({
    required this.item,
    required this.withdrawing,
    required this.withdrawFailed,
  });

  final AbsenceItem item;
  final bool withdrawing;
  final bool withdrawFailed;

  bool get withdrawn => item.absence.data.status == AbsenceStatus.withdrawn;

  /// Withdrawn after a substitute had taken some of it: the school tells them.
  bool get substituteAlreadyHad =>
      withdrawn &&
      item.shifts.any(
        (s) => coverStatusOf(s.data.status) == CoverStatus.covered,
      );
}

/// One absence and its shifts (step 10B, Kvittering.html), as live streams,
/// and «Jeg er frisk likevel» with withdrawAbsence. The status of each
/// lesson changes on screen the moment a substitute takes it.
class AbsenceCubit extends Cubit<AbsenceState> {
  AbsenceCubit({
    required StaffData data,
    required StaffActions actions,
    required this.staffId,
    required this.absenceId,
  }) : _data = data,
       _actions = actions,
       super(const AbsenceLoading());

  final StaffData _data;
  final StaffActions _actions;
  final String staffId;
  final String absenceId;

  final List<StreamSubscription<Object?>> _subs = [];
  Doc<Absence>? _absence;
  bool _absencesRead = false;
  List<Doc<Shift>> _shifts = const [];
  bool _withdrawing = false;
  bool _withdrawFailed = false;

  void start() {
    _subs
      ..add(
        _data
            .watchAbsences(staffId)
            .listen(
              (absences) {
                _absencesRead = true;
                final matching = absences.where((a) => a.id == absenceId);
                _absence = matching.isEmpty ? null : matching.first;
                _emit();
              },
              onError: (Object _) {
                _absencesRead = true;
                _emit();
              },
            ),
      )
      ..add(
        _data.watchShiftsOf(absenceId).listen((shifts) {
          _shifts = [...shifts]
            ..sort((a, b) => a.data.startsAt.compareTo(b.data.startsAt));
          _emit();
        }, onError: (Object _) {}),
      );
  }

  /// She is back. Asked once; the screen confirms first.
  Future<void> withdraw() async {
    final current = state;
    if (_withdrawing || current is! AbsenceReady || current.withdrawn) return;
    _withdrawing = true;
    _withdrawFailed = false;
    _emit();
    try {
      await _actions.withdrawAbsence(absenceId);
    } on ActionFailure {
      _withdrawFailed = true;
    } finally {
      _withdrawing = false;
      _emit();
    }
  }

  void _emit() {
    if (isClosed) return;
    final absence = _absence;
    if (absence == null) {
      emit(_absencesRead ? const AbsenceNotFound() : const AbsenceLoading());
      return;
    }
    emit(
      AbsenceReady(
        item: AbsenceItem(absence: absence, shifts: _shifts),
        withdrawing: _withdrawing,
        withdrawFailed: _withdrawFailed,
      ),
    );
  }

  @override
  Future<void> close() async {
    // Every cancel is asked for at once.
    await Future.wait([for (final sub in _subs) sub.cancel()]);
    return super.close();
  }
}
