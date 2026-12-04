import 'dart:async';

import 'package:domain/domain.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// What the last action on the escalation said.
sealed class EscalationNotice {
  const EscalationNotice();
}

/// The server said no to a manual assignment.
final class AssignmentRefused extends EscalationNotice {
  const AssignmentRefused(this.refusal);

  final ManualAssignmentRefusal refusal;
}

/// Someone else solved it first.
final class NoLongerEscalated extends EscalationNotice {
  const NoLongerEscalated();
}

/// The call failed.
final class EscalationActionFailed extends EscalationNotice {
  const EscalationActionFailed();
}

sealed class EscalationState {
  const EscalationState();
}

final class EscalationLoading extends EscalationState {
  const EscalationLoading();
}

final class EscalationNotFound extends EscalationState {
  const EscalationNotFound();
}

final class EscalationReady extends EscalationState {
  const EscalationReady({
    required this.escalation,
    required this.shift,
    required this.substituteNames,
    required this.staffNames,
    required this.now,
    this.busy = false,
    this.notice,
  });

  final Doc<Escalation> escalation;

  /// Null until it has arrived.
  final Shift? shift;
  final Map<String, String> substituteNames;
  final Map<String, String> staffNames;
  final DateTime now;

  /// An action is on its way.
  final bool busy;
  final EscalationNotice? notice;

  bool get resolved => escalation.data.resolvedAt != null;

  EscalationReady copyWith({
    Doc<Escalation>? escalation,
    Shift? shift,
    Map<String, String>? substituteNames,
    Map<String, String>? staffNames,
    DateTime? now,
    bool? busy,
    EscalationNotice? notice,
    bool clearNotice = false,
  }) => EscalationReady(
    escalation: escalation ?? this.escalation,
    shift: shift ?? this.shift,
    substituteNames: substituteNames ?? this.substituteNames,
    staffNames: staffNames ?? this.staffNames,
    now: now ?? this.now,
    busy: busy ?? this.busy,
    notice: clearNotice ? null : notice ?? this.notice,
  );
}

/// One escalation (step 11B, AdminEskalering.html), live, and its three
/// actions: assign one of the candidates, send a wider wave, or mark it
/// solved inside the school. When one of them works, the escalation is
/// resolved in Firestore and the screen says so.
class EscalationCubit extends Cubit<EscalationState> {
  EscalationCubit({
    required AdminData data,
    required AdminActions actions,
    required this.tenantId,
    required this.schoolId,
    required this.escalationId,
    DateTime Function()? clock,
    Stream<void>? ticks,
  }) : _data = data,
       _actions = actions,
       _clock = clock ?? DateTime.now,
       _ticks = ticks ?? Stream<void>.periodic(const Duration(seconds: 30)),
       super(const EscalationLoading());

  final AdminData _data;
  final AdminActions _actions;
  final String tenantId;
  final String schoolId;
  final String escalationId;
  final DateTime Function() _clock;
  final Stream<void> _ticks;

  final _subs = <StreamSubscription<Object?>>[];
  StreamSubscription<Object?>? _shiftSub;
  String? _shiftId;

  Doc<Escalation>? _escalation;
  bool _escalationArrived = false;
  Shift? _shift;
  Map<String, String> _substituteNames = const {};
  Map<String, String> _staffNames = const {};
  bool _busy = false;
  EscalationNotice? _notice;

  void start() {
    _subs.addAll([
      _data.watchEscalation(escalationId).listen((escalation) {
        _escalationArrived = true;
        // Another school's escalation is not found, whatever the rules say.
        _escalation =
            escalation != null && escalation.data.schoolId == schoolId
                ? escalation
                : null;
        _followShift();
        _emit();
      }, onError: (_) => _notFound()),
      _data.watchSubstitutes(tenantId, schoolId).listen((substitutes) {
        _substituteNames = {for (final s in substitutes) s.id: s.data.name};
        _emit();
      }, onError: (_) {}),
      _data.watchStaff(schoolId).listen((staff) {
        _staffNames = {for (final s in staff) s.id: s.data.name};
        _emit();
      }, onError: (_) {}),
      _ticks.listen((_) => _emit()),
    ]);
  }

  void _followShift() {
    final id = _escalation?.data.shiftId;
    if (id == null || id == _shiftId) return;
    _shiftId = id;
    unawaited(_shiftSub?.cancel());
    _shiftSub = _data.watchShift(id).listen((shift) {
      _shift = shift?.data;
      _emit();
    }, onError: (_) {});
  }

  void _notFound() {
    if (isClosed) return;
    emit(const EscalationNotFound());
  }

  void _emit() {
    if (isClosed || !_escalationArrived) return;
    final escalation = _escalation;
    if (escalation == null) {
      emit(const EscalationNotFound());
      return;
    }
    emit(
      EscalationReady(
        escalation: escalation,
        shift: _shift,
        substituteNames: _substituteNames,
        staffNames: _staffNames,
        now: _clock(),
        busy: _busy,
        notice: _notice,
      ),
    );
  }

  Future<void> _act(
    Future<EscalationNotice?> Function(String shiftId) call,
  ) async {
    final current = state;
    if (current is! EscalationReady || current.resolved || _busy) return;
    _busy = true;
    _notice = null;
    _emit();
    try {
      _notice = await call(current.escalation.data.shiftId);
    } on ActionFailure {
      _notice = const EscalationActionFailed();
    }
    _busy = false;
    _emit();
  }

  /// «Tildel» on a candidate.
  Future<void> assign(String substituteId) => _act((shiftId) async {
    final refusal = await _actions.assignManually(
      shiftId: shiftId,
      substituteId: substituteId,
    );
    return refusal == null ? null : AssignmentRefused(refusal);
  });

  /// «Send bredere bølge».
  Future<void> sendNewWave() => _act(
    (shiftId) async =>
        await _actions.sendNewWave(shiftId) ? null : const NoLongerEscalated(),
  );

  /// «Løst internt», with how.
  Future<void> resolve(InternalSolution solution) => _act(
    (shiftId) async =>
        await _actions.resolveEscalation(shiftId, solution)
            ? null
            : const NoLongerEscalated(),
  );

  @override
  Future<void> close() async {
    final all = [..._subs, if (_shiftSub != null) _shiftSub!];
    _subs.clear();
    _shiftSub = null;
    await Future.wait([for (final s in all) s.cancel()]);
    return super.close();
  }
}
