import 'dart:async';

import 'package:domain/domain.dart';

/// A [StaffData] for tests, with no Firebase (step 10B). Set the fields, then
/// call [changed] to push the new values to everyone listening.
class FakeStaffData implements StaffData {
  Staff? profile;
  List<Doc<Absence>> absences = [];
  List<Doc<Shift>> shifts = [];
  List<TimetableEntry> entries = [];

  /// How many times the timetable was read.
  int timetableReads = 0;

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
  Stream<Staff?> watchProfile(String staffId) => _watch(() => profile);

  @override
  Stream<List<Doc<Absence>>> watchAbsences(String staffId) => _watch(
    () => [
      for (final a in absences)
        if (a.data.staffId == staffId) a,
    ],
  );

  @override
  Stream<List<Doc<Shift>>> watchShiftsOf(String absenceId) => _watch(
    () => [
      for (final s in shifts)
        if (s.data.absenceId == absenceId) s,
    ],
  );

  @override
  Future<List<TimetableEntry>> timetable({
    required String tenantId,
    required String schoolId,
    required String staffId,
  }) async {
    timetableReads++;
    return [
      for (final e in entries)
        if (e.staffId == staffId && e.schoolId == schoolId) e,
    ];
  }
}

/// A [StaffActions] for tests: set the answers, and [calls] records what was
/// asked, in order.
class FakeStaffActions implements StaffActions {
  AbsenceReceipt receipt = AbsenceReceipt(
    refusal: null,
    absenceId: 'abs-eva',
    shiftIds: const ['abs-eva_2026-11-19_laerer'],
    firstDispatchAt: DateTime.utc(2026, 11, 19, 5, 30),
  );

  /// When set, every call throws it.
  ActionFailure? failure;

  final List<String> calls = [];

  /// The last request to reportAbsence.
  AbsenceRequest? lastRequest;

  void _check() {
    final failure = this.failure;
    if (failure != null) throw failure;
  }

  @override
  Future<AbsenceReceipt> reportAbsence(AbsenceRequest request) async {
    calls.add('reportAbsence ${request.idempotencyKey}');
    lastRequest = request;
    _check();
    return receipt;
  }

  @override
  Future<void> withdrawAbsence(String absenceId) async {
    calls.add('withdrawAbsence $absenceId');
    _check();
  }
}
