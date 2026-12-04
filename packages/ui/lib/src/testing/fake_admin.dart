import 'dart:async';

import 'package:domain/domain.dart';

/// An [AdminData] for tests, with no Firebase (step 11B). Set the fields,
/// then call [changed] to push the new values to everyone listening.
class FakeAdminData implements AdminData {
  School? school;
  SchoolConfig? config;
  List<Doc<Shift>> shifts = [];
  List<Doc<Offer>> offers = [];
  Map<String, List<Doc<ShiftEvent>>> events = {};
  Map<String, Absence> absences = {};
  List<Doc<Escalation>> escalations = [];
  List<Doc<AdminTask>> tasks = [];
  List<Doc<Staff>> staff = [];
  List<Doc<Substitute>> substitutes = [];

  /// When set, the shifts of the day fail with it.
  Object? shiftsError;

  /// Which days were asked for, in order.
  final days = <LocalDate>[];

  final _changes = StreamController<void>.broadcast();

  void changed() => _changes.add(null);

  /// A StreamController, not an async* generator, so cancelling is at once
  /// (see FakeSubstituteData).
  Stream<T> _watch<T>(T Function() read) {
    StreamSubscription<void>? changes;
    late final StreamController<T> controller;
    controller = StreamController<T>(
      onListen: () {
        controller.add(read());
        changes = _changes.stream.listen((_) => controller.add(read()));
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream;
  }

  @override
  Stream<School?> watchSchool(String schoolId) => _watch(() => school);

  @override
  Stream<SchoolConfig?> watchConfig(String schoolId) => _watch(() => config);

  @override
  Stream<List<Doc<Shift>>> watchShiftsOn(String schoolId, LocalDate date) {
    days.add(date);
    final error = shiftsError;
    if (error != null) return Stream.error(error);
    return _watch(
      () => [
        for (final s in shifts)
          if (s.data.schoolId == schoolId && s.data.date == date) s,
      ],
    );
  }

  @override
  Stream<Doc<Shift>?> watchShift(String shiftId) => _watch(() {
    for (final s in shifts) {
      if (s.id == shiftId) return s;
    }
    return null;
  });

  @override
  Stream<List<Doc<Offer>>> watchOffersOf(String schoolId, String shiftId) =>
      _watch(
        () => [
          for (final o in offers)
            if (o.data.shiftId == shiftId) o,
        ],
      );

  @override
  Stream<List<Doc<ShiftEvent>>> watchEventsOf(String shiftId) =>
      _watch(() => events[shiftId] ?? const []);

  @override
  Stream<Absence?> watchAbsence(String absenceId) =>
      _watch(() => absences[absenceId]);

  @override
  Stream<List<Doc<Escalation>>> watchOpenEscalations(String schoolId) => _watch(
    () => [
      for (final e in escalations)
        if (e.data.schoolId == schoolId && e.data.resolvedAt == null) e,
    ],
  );

  @override
  Stream<Doc<Escalation>?> watchEscalation(String escalationId) => _watch(() {
    for (final e in escalations) {
      if (e.id == escalationId) return e;
    }
    return null;
  });

  @override
  Stream<List<Doc<AdminTask>>> watchOpenTasks(String schoolId) => _watch(
    () => [
      for (final t in tasks)
        if (t.data.schoolId == schoolId &&
            t.data.status == AdminTaskStatus.open)
          t,
    ],
  );

  @override
  Stream<List<Doc<Staff>>> watchStaff(String schoolId) => _watch(
    () => [
      for (final s in staff)
        if (s.data.schoolId == schoolId) s,
    ],
  );

  @override
  Stream<List<Doc<Substitute>>> watchSubstitutes(
    String tenantId,
    String schoolId,
  ) => _watch(
    () => [
      for (final s in substitutes)
        if (s.data.tenantId == tenantId && s.data.schoolIds.contains(schoolId))
          s,
    ],
  );
}

/// An [AdminActions] for tests: set the answers, and [calls] records what
/// was asked, in order.
class FakeAdminActions implements AdminActions {
  ManualAssignmentRefusal? assignmentRefusal;
  bool newWaveSent = true;
  bool resolved = true;
  ConfigRefusal? configRefusal;
  bool closed = true;
  AbsenceReceipt receipt = AbsenceReceipt(
    refusal: null,
    absenceId: 'abs_rektor',
    shiftIds: const ['abs_rektor_2026-11-19_laerer'],
    firstDispatchAt: DateTime.utc(2026, 11, 19, 5, 30),
  );

  /// When set, every call throws it.
  ActionFailure? failure;

  final calls = <String>[];
  ConfigChangeRequest? lastConfigChange;
  AdminAbsenceRequest? lastAbsence;

  void _check() {
    final error = failure;
    if (error != null) throw error;
  }

  @override
  Future<ManualAssignmentRefusal?> assignManually({
    required String shiftId,
    required String substituteId,
  }) async {
    calls.add('assignManually $shiftId $substituteId');
    _check();
    return assignmentRefusal;
  }

  @override
  Future<bool> sendNewWave(String shiftId) async {
    calls.add('sendNewWave $shiftId');
    _check();
    return newWaveSent;
  }

  @override
  Future<bool> resolveEscalation(
    String shiftId,
    InternalSolution solution,
  ) async {
    calls.add('resolveEscalation $shiftId ${solution.value}');
    _check();
    return resolved;
  }

  @override
  Future<ConfigRefusal?> updateSchoolConfig(ConfigChangeRequest request) async {
    calls.add('updateSchoolConfig ${request.expectedVersion}');
    lastConfigChange = request;
    _check();
    return configRefusal;
  }

  @override
  Future<AbsenceReceipt> createAbsence(AdminAbsenceRequest request) async {
    calls.add('createAbsence ${request.absence.idempotencyKey}');
    lastAbsence = request;
    _check();
    return receipt;
  }

  @override
  Future<bool> closeAdminTask(String taskId) async {
    calls.add('closeAdminTask $taskId');
    _check();
    return closed;
  }
}
