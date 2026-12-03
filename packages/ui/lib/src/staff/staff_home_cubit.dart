import 'dart:async';

import 'package:domain/domain.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// One absence with its shifts, as the lists show it.
class AbsenceItem {
  const AbsenceItem({required this.absence, required this.shifts});

  final Doc<Absence> absence;

  /// Sorted by start. Empty until read, or when nothing needed cover.
  final List<Doc<Shift>> shifts;

  /// Shifts that still count: not withdrawn or cancelled.
  List<Doc<Shift>> get needed => [
    for (final s in shifts)
      if (coverStatusOf(s.data.status) != CoverStatus.withdrawn) s,
  ];

  int get coveredCount =>
      needed
          .where((s) => coverStatusOf(s.data.status) == CoverStatus.covered)
          .length;

  /// Lessons across the needed shifts, for "2 av 3 timer dekket".
  int get lessonCount =>
      needed.fold(0, (sum, s) => sum + s.data.lessons.length);

  int get coveredLessonCount => needed
      .where((s) => coverStatusOf(s.data.status) == CoverStatus.covered)
      .fold(0, (sum, s) => sum + s.data.lessons.length);
}

enum StaffHomeStatus { loading, ready, failed }

class StaffHomeState {
  const StaffHomeState({
    required this.status,
    required this.name,
    required this.current,
    required this.recent,
  });

  static const loading = StaffHomeState(
    status: StaffHomeStatus.loading,
    name: '',
    current: [],
    recent: [],
  );

  final StaffHomeStatus status;

  /// Her name, for «Hei, Eva». Empty until the profile is read.
  final String name;

  /// Active absences that are not over, the first one first.
  final List<AbsenceItem> current;

  /// Over or withdrawn the last 14 days, the latest first.
  final List<AbsenceItem> recent;
}

/// The staff start page (step 10B): her absences, each with its shifts, as
/// live streams. When a substitute takes a lesson, «2 av 3 timer dekket»
/// changes at once.
class StaffHomeCubit extends Cubit<StaffHomeState> {
  StaffHomeCubit({
    required StaffData data,
    required this.staffId,
    DateTime Function()? clock,
  }) : _data = data,
       _clock = clock ?? DateTime.now,
       super(StaffHomeState.loading);

  final StaffData _data;
  final String staffId;
  final DateTime Function() _clock;

  static const recentDays = 14;

  final List<StreamSubscription<Object?>> _main = [];
  final Map<String, StreamSubscription<Object?>> _shiftSubs = {};
  final Map<String, List<Doc<Shift>>> _shifts = {};
  List<Doc<Absence>>? _absences;
  String _name = '';

  void start() {
    _main
      ..add(
        _data.watchProfile(staffId).listen((staff) {
          _name = staff?.name ?? '';
          _rebuild();
        }, onError: (Object _) {}),
      )
      ..add(
        _data.watchAbsences(staffId).listen((absences) {
          _absences = absences;
          _followShifts();
          _rebuild();
        }, onError: (Object _) => _fail()),
      );
  }

  Future<void> retry() async {
    await _stop();
    _absences = null;
    _shifts.clear();
    emit(StaffHomeState.loading);
    start();
  }

  /// The absences worth showing: not over, or within [recentDays].
  List<Doc<Absence>> _shown() {
    final cutoff = _clock().subtract(const Duration(days: recentDays));
    return [
      for (final a in _absences ?? const <Doc<Absence>>[])
        if (a.data.endsAt.isAfter(cutoff)) a,
    ];
  }

  void _followShifts() {
    final ids = {for (final a in _shown()) a.id};
    for (final id in _shiftSubs.keys.toList()) {
      if (!ids.contains(id)) {
        unawaited(_shiftSubs.remove(id)!.cancel());
        _shifts.remove(id);
      }
    }
    for (final id in ids) {
      _shiftSubs[id] ??= _data.watchShiftsOf(id).listen((shifts) {
        _shifts[id] = [...shifts]
          ..sort((a, b) => a.data.startsAt.compareTo(b.data.startsAt));
        _rebuild();
      }, onError: (Object _) {});
    }
  }

  void _rebuild() {
    if (isClosed || _absences == null) return;
    final now = _clock();
    final items = [
      for (final a in _shown())
        AbsenceItem(absence: a, shifts: _shifts[a.id] ?? const []),
    ];
    bool isCurrent(AbsenceItem i) =>
        i.absence.data.status == AbsenceStatus.active &&
        i.absence.data.endsAt.isAfter(now);
    emit(
      StaffHomeState(
        status: StaffHomeStatus.ready,
        name: _name,
        current:
            items.where(isCurrent).toList()..sort(
              (a, b) =>
                  a.absence.data.startsAt.compareTo(b.absence.data.startsAt),
            ),
        recent:
            items.where((i) => !isCurrent(i)).toList()..sort(
              (a, b) =>
                  b.absence.data.startsAt.compareTo(a.absence.data.startsAt),
            ),
      ),
    );
  }

  void _fail() {
    if (!isClosed) {
      emit(
        const StaffHomeState(
          status: StaffHomeStatus.failed,
          name: '',
          current: [],
          recent: [],
        ),
      );
    }
  }

  Future<void> _stop() async {
    // Every cancel is asked for at once.
    final cancels = [
      for (final sub in [..._main, ..._shiftSubs.values]) sub.cancel(),
    ];
    _main.clear();
    _shiftSubs.clear();
    await Future.wait(cancels);
  }

  @override
  Future<void> close() async {
    await _stop();
    return super.close();
  }
}
