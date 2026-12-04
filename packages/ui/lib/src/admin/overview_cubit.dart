import 'dart:async';

import 'package:domain/domain.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../substitute/formatting.dart';
import 'admin_texts.dart';

/// One row in the table of the day.
class ShiftRow {
  const ShiftRow({
    required this.shift,
    required this.awayName,
    required this.reportedAt,
    required this.source,
    required this.substituteName,
    required this.wave,
    required this.asked,
    required this.escalationId,
  });

  final Doc<Shift> shift;

  /// Who is away, from the absence (decisions/0021, 5a).
  final String? awayName;
  final DateTime? reportedAt;
  final AbsenceSource? source;

  /// The substitute who has it or is taking it.
  final String? substituteName;

  /// The latest wave that went out, 0 before the first.
  final int wave;

  /// Offers that went out, all waves for an escalation, else this wave.
  final int asked;

  /// The open escalation, for «Løs nå».
  final String? escalationId;

  ShiftStatus get status => shift.data.status;

  /// «Åpne»: still needs someone, or is about to get her.
  bool get isOpen => switch (status) {
    ShiftStatus.pending ||
    ShiftStatus.offering ||
    ShiftStatus.claimed ||
    ShiftStatus.escalated => true,
    _ => false,
  };

  /// «Dekket»: a substitute has it.
  bool get isCovered => switch (status) {
    ShiftStatus.confirmed ||
    ShiftStatus.completed ||
    ShiftStatus.manuallyAssigned => true,
    _ => false,
  };

  /// «Tildel manuelt» is offered (decisions/0021, 1a). Escalated goes
  /// through its own screen with the ranked candidates.
  bool get canAssign => switch (status) {
    ShiftStatus.pending || ShiftStatus.offering || ShiftStatus.unfilled => true,
    _ => false,
  };
}

/// An open escalation, with its shift when it has arrived.
class EscalationItem {
  const EscalationItem({required this.escalation, required this.shift});

  final Doc<Escalation> escalation;
  final Shift? shift;
}

/// One line in the activity feed.
class ActivityItem {
  const ActivityItem({required this.at, required this.text});

  final DateTime at;
  final String text;
}

enum OverviewStatus { loading, ready, failed }

enum ShiftFilter { all, open, covered }

class OverviewState {
  const OverviewState({
    required this.status,
    required this.day,
    required this.today,
    required this.now,
    this.schoolName = '',
    this.adminName = '',
    this.config,
    this.rows = const [],
    this.counts = const OverviewCounts(
      today: 0,
      coveredAutomatically: 0,
      sentOut: 0,
      needsYou: 0,
    ),
    this.filter = ShiftFilter.all,
    this.escalations = const [],
    this.tasks = const [],
    this.activity = const [],
    this.substitutes = const [],
    this.staff = const [],
    this.substituteNames = const {},
  });

  final OverviewStatus status;

  /// The day shown, and the real today.
  final LocalDate day;
  final LocalDate today;
  final DateTime now;
  final String schoolName;
  final String adminName;

  /// Null until it has arrived, or when the school has none.
  final SchoolConfig? config;

  /// Every shift of the day, by start.
  final List<ShiftRow> rows;
  final OverviewCounts counts;
  final ShiftFilter filter;
  final List<EscalationItem> escalations;

  /// Open tasks in the inbox, escalations not included.
  final List<Doc<AdminTask>> tasks;

  /// Newest first.
  final List<ActivityItem> activity;

  /// Active substitutes at the school, by name, for «Tildel manuelt».
  final List<Doc<Substitute>> substitutes;

  /// Active staff at the school, by name, for «Nytt behov».
  final List<Doc<Staff>> staff;
  final Map<String, String> substituteNames;

  bool get dispatchEnabled => config?.dispatchEnabled ?? true;

  /// When something last happened, for «sist endret».
  DateTime? get lastChange => activity.isEmpty ? null : activity.first.at;

  List<ShiftRow> get shown => switch (filter) {
    ShiftFilter.all => rows,
    ShiftFilter.open => [
      for (final row in rows)
        if (row.isOpen) row,
    ],
    ShiftFilter.covered => [
      for (final row in rows)
        if (row.isCovered) row,
    ],
  };

  OverviewState copyWith({
    OverviewStatus? status,
    LocalDate? day,
    LocalDate? today,
    DateTime? now,
    String? schoolName,
    String? adminName,
    SchoolConfig? config,
    List<ShiftRow>? rows,
    OverviewCounts? counts,
    ShiftFilter? filter,
    List<EscalationItem>? escalations,
    List<Doc<AdminTask>>? tasks,
    List<ActivityItem>? activity,
    List<Doc<Substitute>>? substitutes,
    List<Doc<Staff>>? staff,
    Map<String, String>? substituteNames,
  }) => OverviewState(
    status: status ?? this.status,
    day: day ?? this.day,
    today: today ?? this.today,
    now: now ?? this.now,
    schoolName: schoolName ?? this.schoolName,
    adminName: adminName ?? this.adminName,
    config: config ?? this.config,
    rows: rows ?? this.rows,
    counts: counts ?? this.counts,
    filter: filter ?? this.filter,
    escalations: escalations ?? this.escalations,
    tasks: tasks ?? this.tasks,
    activity: activity ?? this.activity,
    substitutes: substitutes ?? this.substitutes,
    staff: staff ?? this.staff,
    substituteNames: substituteNames ?? this.substituteNames,
  );
}

/// The day in admin web (step 11B, AdminOversikt.html), live: the shifts,
/// what went out and what came back, the escalations and the inbox.
///
/// Streams: the school, its config, the shifts of the day, the open
/// escalations and tasks, the staff and the substitutes. And for each shift
/// of the day its offers and events, and its absence. A tick every 30
/// seconds moves the countdowns.
class OverviewCubit extends Cubit<OverviewState> {
  OverviewCubit({
    required AdminData data,
    required AdminActions actions,
    required this.tenantId,
    required this.schoolId,
    required this.staffId,
    DateTime Function()? clock,
    Stream<void>? ticks,
  }) : _data = data,
       _actions = actions,
       _clock = clock ?? DateTime.now,
       _ticks = ticks ?? Stream<void>.periodic(const Duration(seconds: 30)),
       super(_initial(clock ?? DateTime.now));

  static OverviewState _initial(DateTime Function() clock) {
    final now = clock();
    final today = localDateOf(now);
    return OverviewState(
      status: OverviewStatus.loading,
      day: today,
      today: today,
      now: now,
    );
  }

  final AdminData _data;
  final AdminActions _actions;
  final String tenantId;
  final String schoolId;
  final String staffId;
  final DateTime Function() _clock;
  final Stream<void> _ticks;

  final _subs = <StreamSubscription<Object?>>[];
  StreamSubscription<Object?>? _daySub;
  final _shiftSubs = <String, List<StreamSubscription<Object?>>>{};
  final _absenceSubs = <String, StreamSubscription<Object?>>{};
  final _escalationShiftSubs = <String, StreamSubscription<Object?>>{};

  School? _school;
  SchoolConfig? _config;
  List<Doc<Shift>>? _shifts;
  List<Doc<Escalation>> _escalations = const [];
  List<Doc<AdminTask>> _tasks = const [];
  List<Doc<Staff>> _staff = const [];
  List<Doc<Substitute>> _substitutes = const [];
  final _offers = <String, List<Doc<Offer>>>{};
  final _events = <String, List<Doc<ShiftEvent>>>{};
  final _absences = <String, Absence?>{};
  final _escalationShifts = <String, Shift?>{};

  void start() {
    _subs.addAll([
      _data.watchSchool(schoolId).listen((school) {
        _school = school;
        _rebuild();
      }, onError: _failed),
      _data.watchConfig(schoolId).listen((config) {
        _config = config;
        _rebuild();
      }, onError: _failed),
      _data.watchOpenEscalations(schoolId).listen((escalations) {
        _escalations = escalations;
        _followEscalationShifts();
        _rebuild();
      }, onError: _failed),
      _data.watchOpenTasks(schoolId).listen((tasks) {
        _tasks = tasks;
        _rebuild();
      }, onError: _failed),
      _data.watchStaff(schoolId).listen((staff) {
        _staff = staff;
        _rebuild();
      }, onError: _failed),
      _data.watchSubstitutes(tenantId, schoolId).listen((substitutes) {
        _substitutes = substitutes;
        _rebuild();
      }, onError: _failed),
      _ticks.listen((_) => _onTick()),
    ]);
    _watchDay(state.day);
  }

  /// After a failure: everything from the start.
  Future<void> retry() async {
    await _cancelAll();
    emit(state.copyWith(status: OverviewStatus.loading));
    start();
  }

  void setFilter(ShiftFilter filter) => emit(state.copyWith(filter: filter));

  void showDay(LocalDate day) {
    if (day == state.day) return;
    emit(
      state.copyWith(
        day: day,
        status: OverviewStatus.loading,
        rows: const [],
        activity: const [],
      ),
    );
    _watchDay(day);
  }

  void previousDay() => showDay(addDays(state.day, -1));

  void nextDay() => showDay(addDays(state.day, 1));

  void showToday() => showDay(localDateOf(_clock()));

  /// «Pause all utsending», and on again. Null when saved, else why not.
  /// Throws ActionFailure when the call fails.
  Future<ConfigRefusal?> setDispatch({
    required bool enabled,
    required String reason,
  }) async {
    final config = _config;
    if (config == null) return ConfigRefusal.staleVersion;
    return _actions.updateSchoolConfig(
      ConfigChangeRequest(
        schoolId: schoolId,
        expectedVersion: config.version,
        settings: ConfigSwitches.of(config).copyWith(dispatchEnabled: enabled),
        reason: reason,
      ),
    );
  }

  /// «Lukk» on a task. Throws ActionFailure when the call fails.
  Future<bool> closeTask(String taskId) => _actions.closeAdminTask(taskId);

  void _watchDay(LocalDate day) {
    unawaited(_daySub?.cancel());
    _daySub = null;
    _shifts = null;
    _dropShiftsExcept(const {});
    _daySub = _data.watchShiftsOn(schoolId, day).listen((shifts) {
      _shifts = shifts;
      _followShifts();
      _rebuild();
    }, onError: _failed);
  }

  /// Offers, events and absence for each shift of the day, and nothing more.
  void _followShifts() {
    final shifts = _shifts ?? const <Doc<Shift>>[];
    final ids = {for (final s in shifts) s.id};
    _dropShiftsExcept(ids);
    for (final shift in shifts) {
      if (!_shiftSubs.containsKey(shift.id)) {
        _shiftSubs[shift.id] = [
          _data.watchOffersOf(schoolId, shift.id).listen((offers) {
            _offers[shift.id] = offers;
            _rebuild();
          }, onError: _failed),
          _data.watchEventsOf(shift.id).listen((events) {
            _events[shift.id] = events;
            _rebuild();
          }, onError: _failed),
        ];
      }
      final absenceId = shift.data.absenceId;
      if (!_absenceSubs.containsKey(absenceId)) {
        _absenceSubs[absenceId] = _data.watchAbsence(absenceId).listen((
          absence,
        ) {
          _absences[absenceId] = absence;
          _rebuild();
        }, onError: _failed);
      }
    }
  }

  void _dropShiftsExcept(Set<String> keep) {
    for (final id in [..._shiftSubs.keys]) {
      if (keep.contains(id)) continue;
      for (final sub in _shiftSubs.remove(id)!) {
        unawaited(sub.cancel());
      }
      _offers.remove(id);
      _events.remove(id);
    }
    final absenceIds = {
      for (final s in _shifts ?? const <Doc<Shift>>[])
        if (keep.contains(s.id)) s.data.absenceId,
    };
    for (final id in [..._absenceSubs.keys]) {
      if (absenceIds.contains(id)) continue;
      unawaited(_absenceSubs.remove(id)!.cancel());
      _absences.remove(id);
    }
  }

  /// The shift of each open escalation, which may be on another day.
  void _followEscalationShifts() {
    final ids = {for (final e in _escalations) e.data.shiftId};
    for (final id in [..._escalationShiftSubs.keys]) {
      if (ids.contains(id)) continue;
      unawaited(_escalationShiftSubs.remove(id)!.cancel());
      _escalationShifts.remove(id);
    }
    for (final id in ids) {
      _escalationShiftSubs.putIfAbsent(
        id,
        () => _data.watchShift(id).listen((shift) {
          _escalationShifts[id] = shift?.data;
          _rebuild();
        }, onError: _failed),
      );
    }
  }

  void _onTick() {
    final now = _clock();
    final today = localDateOf(now);
    // Past midnight on «I dag»: follow to the new day.
    if (today != state.today && state.day == state.today) {
      emit(state.copyWith(today: today));
      showDay(today);
      return;
    }
    emit(state.copyWith(now: now, today: today));
  }

  void _failed(Object error, StackTrace stack) {
    if (isClosed) return;
    emit(state.copyWith(status: OverviewStatus.failed));
  }

  void _rebuild() {
    if (isClosed) return;
    final shifts = _shifts;
    final now = _clock();
    final substituteNames = {for (final s in _substitutes) s.id: s.data.name};
    final staffNames = {for (final s in _staff) s.id: s.data.name};
    final escalationOf = {for (final e in _escalations) e.data.shiftId: e.id};

    final rows = <ShiftRow>[];
    final activity = <ActivityItem>[];
    for (final shift in shifts ?? const <Doc<Shift>>[]) {
      final data = shift.data;
      final offers = _offers[shift.id] ?? const <Doc<Offer>>[];
      final sent = [
        for (final o in offers)
          if (o.data.sentAt != null) o.data,
      ];
      final wave = sent.fold(0, (max, o) => o.wave > max ? o.wave : max);
      final absence = _absences[data.absenceId];
      final assigned = data.assignedSubstituteId;
      rows.add(
        ShiftRow(
          shift: shift,
          awayName: absence == null ? null : staffNames[absence.staffId],
          reportedAt: absence?.reportedAt,
          source: absence?.source,
          substituteName: assigned == null ? null : substituteNames[assigned],
          wave: wave,
          asked:
              data.status == ShiftStatus.escalated
                  ? sent.length
                  : sent.where((o) => o.wave == wave).length,
          escalationId: escalationOf[shift.id],
        ),
      );

      final title = shiftTitleText(data);
      for (final event in _events[shift.id] ?? const <Doc<ShiftEvent>>[]) {
        final e = event.data;
        final actor =
            e.to == ShiftStatus.manuallyAssigned ||
                    e.to == ShiftStatus.confirmed
                ? assigned
                : e.actor == ShiftEventActor.substitute
                ? e.actorId
                : null;
        final text = AdminTexts.eventText(
          e,
          title,
          actor == null ? null : substituteNames[actor],
        );
        if (text != null) activity.add(ActivityItem(at: e.at, text: text));
      }
      for (final offer in offers) {
        final o = offer.data;
        final answeredAt = o.respondedAt;
        if (o.status == OfferStatus.declined && answeredAt != null) {
          activity.add(
            ActivityItem(
              at: answeredAt,
              text: AdminTexts.declined(title, substituteNames[o.substituteId]),
            ),
          );
        }
      }
    }
    rows.sort((a, b) {
      final byStart = a.shift.data.startsAt.compareTo(b.shift.data.startsAt);
      return byStart != 0
          ? byStart
          : shiftTitleText(
            a.shift.data,
          ).compareTo(shiftTitleText(b.shift.data));
    });
    activity.sort((a, b) => b.at.compareTo(a.at));

    final escalations = [
      for (final e in _escalations)
        EscalationItem(escalation: e, shift: _escalationShifts[e.data.shiftId]),
    ]..sort(
      (a, b) =>
          a.escalation.data.createdAt.compareTo(b.escalation.data.createdAt),
    );

    final activeSubstitutes = [
      for (final s in _substitutes)
        if (s.data.status == SubstituteStatus.active) s,
    ]..sort((a, b) => a.data.name.compareTo(b.data.name));
    final activeStaff = [
      for (final s in _staff)
        if (s.data.active) s,
    ]..sort((a, b) => a.data.name.compareTo(b.data.name));

    emit(
      OverviewState(
        status:
            shifts == null
                ? (state.status == OverviewStatus.failed
                    ? OverviewStatus.failed
                    : OverviewStatus.loading)
                : state.status == OverviewStatus.failed
                ? OverviewStatus.failed
                : OverviewStatus.ready,
        day: state.day,
        today: state.today,
        now: now,
        schoolName: _school?.name ?? '',
        adminName: staffNames[staffId] ?? '',
        config: _config,
        rows: rows,
        counts: overviewCounts(rows.map((r) => r.status)),
        filter: state.filter,
        escalations: escalations,
        tasks: [
          for (final t in _tasks)
            if (t.data.kind != AdminTaskKind.escalation) t,
        ]..sort((a, b) => b.data.createdAt.compareTo(a.data.createdAt)),
        activity: activity.length > 15 ? activity.sublist(0, 15) : activity,
        substitutes: activeSubstitutes,
        staff: activeStaff,
        substituteNames: substituteNames,
      ),
    );
  }

  Future<void> _cancelAll() async {
    final all = <StreamSubscription<Object?>>[
      ..._subs,
      if (_daySub != null) _daySub!,
      for (final list in _shiftSubs.values) ...list,
      ..._absenceSubs.values,
      ..._escalationShiftSubs.values,
    ];
    _subs.clear();
    _daySub = null;
    _shiftSubs.clear();
    _absenceSubs.clear();
    _escalationShiftSubs.clear();
    _offers.clear();
    _events.clear();
    _absences.clear();
    _escalationShifts.clear();
    _shifts = null;
    await Future.wait([for (final s in all) s.cancel()]);
  }

  @override
  Future<void> close() async {
    await _cancelAll();
    return super.close();
  }
}
