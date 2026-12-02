import 'dart:async';

import 'package:domain/domain.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'formatting.dart';

enum DayStatus { loading, ready, failed }

class DayState {
  const DayState({
    required this.status,
    required this.day,
    required this.today,
    required this.now,
    required this.overview,
    this.myShifts = MyShifts.empty,
  });

  final DayStatus status;

  /// The day shown.
  final LocalDate day;
  final LocalDate today;

  /// The time the overview was built, for countdowns.
  final DateTime now;
  final DayOverview overview;

  /// "Mine oppdrag" (step 9B2), from the same streams.
  final MyShifts myShifts;

  DayState copyWith({
    DayStatus? status,
    LocalDate? day,
    LocalDate? today,
    DateTime? now,
    DayOverview? overview,
    MyShifts? myShifts,
  }) => DayState(
    status: status ?? this.status,
    day: day ?? this.day,
    today: today ?? this.today,
    now: now ?? this.now,
    overview: overview ?? this.overview,
    myShifts: myShifts ?? this.myShifts,
  );
}

const _empty = DayOverview(
  items: [],
  openCount: 0,
  nextDeadline: null,
  nextOpenOfferId: null,
  busyDays: {},
);

/// "Dagen min" (step 9B). Listens to her offers and assignments, and to the
/// shift and school behind each, and builds the day with buildDayOverview
/// every time something changes. A tick rebuilds it as time passes, so an
/// offer turns from open to closed at its deadline without a reload.
///
/// Every source is a stream from [SubstituteData]: when someone else takes a
/// shift, the row changes to «Tatt av en annen» at once.
///
/// "Mine oppdrag" (step 9B2) is built from the same streams with
/// buildMyShifts, so both tabs always agree and nothing is read twice.
class DayCubit extends Cubit<DayState> {
  DayCubit({
    required SubstituteData data,
    required this.substituteId,
    DateTime Function()? clock,
    Stream<void>? ticks,
  }) : _data = data,
       _clock = clock ?? DateTime.now,
       _ticks = ticks ?? Stream<void>.periodic(const Duration(seconds: 30)),
       super(_initial(clock ?? DateTime.now));

  static DayState _initial(DateTime Function() clock) {
    final now = clock();
    final today = localDateOf(now);
    return DayState(
      status: DayStatus.loading,
      day: today,
      today: today,
      now: now,
      overview: _empty,
    );
  }

  final SubstituteData _data;
  final String substituteId;
  final DateTime Function() _clock;
  final Stream<void> _ticks;

  List<Doc<Offer>>? _offers;
  List<Doc<Assignment>>? _assignments;
  final Map<String, Shift> _shifts = {};
  final Map<String, String> _schoolNames = {};

  final List<StreamSubscription<Object?>> _main = [];
  final Map<String, StreamSubscription<Object?>> _shiftSubs = {};
  final Map<String, StreamSubscription<Object?>> _schoolSubs = {};

  /// Starts listening. Call once.
  void start() {
    _main
      ..add(
        _data.watchOffers(substituteId).listen((offers) {
          _offers = offers;
          _followShifts();
          _rebuild();
        }, onError: (Object _) => _fail()),
      )
      ..add(
        _data.watchAssignments(substituteId).listen((assignments) {
          _assignments = assignments;
          _followShifts();
          _rebuild();
        }, onError: (Object _) => _fail()),
      )
      ..add(_ticks.listen((_) => _rebuild()));
  }

  /// Shows another day.
  void selectDay(LocalDate day) {
    emit(state.copyWith(day: day));
    _rebuild();
  }

  /// After a failure: starts over.
  Future<void> retry() async {
    await _stop();
    _offers = null;
    _assignments = null;
    _shifts.clear();
    _schoolNames.clear();
    emit(state.copyWith(status: DayStatus.loading));
    start();
  }

  /// Follows the shift of every offer and assignment, and stops following
  /// the ones no longer needed.
  void _followShifts() {
    final wanted = {
      for (final offer in _offers ?? const <Doc<Offer>>[]) offer.data.shiftId,
      for (final a in _assignments ?? const <Doc<Assignment>>[]) a.data.shiftId,
    };
    for (final id in _shiftSubs.keys.toList()) {
      if (!wanted.contains(id)) {
        unawaited(_shiftSubs.remove(id)!.cancel());
        _shifts.remove(id);
      }
    }
    for (final id in wanted) {
      _shiftSubs[id] ??= _data.watchShift(id).listen((shift) {
        if (shift == null) {
          _shifts.remove(id);
        } else {
          _shifts[id] = shift.data;
          _followSchool(shift.data.schoolId);
        }
        _rebuild();
      }, onError: (Object _) {});
    }
  }

  void _followSchool(String schoolId) {
    _schoolSubs[schoolId] ??= _data.watchSchool(schoolId).listen((school) {
      if (school != null) {
        _schoolNames[schoolId] = school.name;
        _rebuild();
      }
    }, onError: (Object _) {});
  }

  void _rebuild() {
    final offers = _offers;
    final assignments = _assignments;
    if (offers == null || assignments == null || isClosed) {
      return;
    }
    final now = _clock();
    final today = localDateOf(now);
    final shifts = Map.of(_shifts);
    final schoolNames = Map.of(_schoolNames);
    emit(
      state.copyWith(
        status: DayStatus.ready,
        now: now,
        today: today,
        overview: buildDayOverview(
          DayInput(
            substituteId: substituteId,
            day: state.day,
            now: now,
            offers: offers,
            shifts: shifts,
            assignments: assignments,
            schoolNames: schoolNames,
          ),
        ),
        myShifts: buildMyShifts(
          MyShiftsInput(
            substituteId: substituteId,
            today: today,
            now: now,
            offers: offers,
            shifts: shifts,
            assignments: assignments,
            schoolNames: schoolNames,
          ),
        ),
      ),
    );
  }

  void _fail() {
    if (!isClosed) emit(state.copyWith(status: DayStatus.failed));
  }

  Future<void> _stop() async {
    // Every cancel is asked for at once, so the tick timer stops right away.
    final cancels = [
      for (final sub in [..._main, ..._shiftSubs.values, ..._schoolSubs.values])
        sub.cancel(),
    ];
    _main.clear();
    _shiftSubs.clear();
    _schoolSubs.clear();
    await Future.wait(cancels);
  }

  @override
  Future<void> close() async {
    await _stop();
    return super.close();
  }
}
