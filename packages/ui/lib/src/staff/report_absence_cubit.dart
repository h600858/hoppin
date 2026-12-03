import 'package:domain/domain.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../substitute/formatting.dart';

/// The quick choices for the day.
enum DayChoice { today, tomorrow, date }

/// Whole day, part of the day, or several whole days.
enum SpanChoice { wholeDay, partOfDay, severalDays }

enum ReportStatus { loading, editing, sending, refused, failed, sent }

class ReportAbsenceState {
  const ReportAbsenceState({
    required this.status,
    required this.dayChoice,
    required this.date,
    required this.span,
    required this.lastDate,
    required this.lessons,
    required this.picked,
    required this.note,
    required this.refusal,
    required this.receipt,
  });

  final ReportStatus status;
  final DayChoice dayChoice;

  /// The first day.
  final LocalDate date;
  final SpanChoice span;

  /// The last day, for several days.
  final LocalDate? lastDate;

  /// Her lessons on [date], from lessonsOn.
  final List<TimetableEntry> lessons;

  /// The lessons she tapped, by index in [lessons], for part of the day.
  final Set<int> picked;
  final String note;
  final AbsenceRefusal? refusal;

  /// Set when [status] is sent.
  final AbsenceReceipt? receipt;

  /// The lessons she is away from: all for a whole day, and for part of the
  /// day everything from the first lesson she tapped to the last, also the
  /// ones in between.
  List<int> get covered {
    if (span != SpanChoice.partOfDay) {
      return [for (var i = 0; i < lessons.length; i++) i];
    }
    if (picked.isEmpty) return const [];
    final first = picked.reduce((a, b) => a < b ? a : b);
    final last = picked.reduce((a, b) => a > b ? a : b);
    return [for (var i = first; i <= last; i++) i];
  }

  /// The days, for several days.
  int get days =>
      span == SpanChoice.severalDays && lastDate != null
          ? DateTime.utc(lastDate!.year, lastDate!.month, lastDate!.day)
                  .difference(DateTime.utc(date.year, date.month, date.day))
                  .inDays +
              1
          : 1;

  /// Part of the day needs at least one lesson, several days a last day.
  bool get complete => switch (span) {
    SpanChoice.wholeDay => true,
    SpanChoice.partOfDay => picked.isNotEmpty,
    SpanChoice.severalDays => lastDate != null,
  };

  ReportAbsenceState copyWith({
    ReportStatus? status,
    DayChoice? dayChoice,
    LocalDate? date,
    SpanChoice? span,
    LocalDate? lastDate,
    bool clearLastDate = false,
    List<TimetableEntry>? lessons,
    Set<int>? picked,
    String? note,
    AbsenceRefusal? refusal,
    AbsenceReceipt? receipt,
  }) => ReportAbsenceState(
    status: status ?? this.status,
    dayChoice: dayChoice ?? this.dayChoice,
    date: date ?? this.date,
    span: span ?? this.span,
    lastDate: clearLastDate ? null : (lastDate ?? this.lastDate),
    lessons: lessons ?? this.lessons,
    picked: picked ?? this.picked,
    note: note ?? this.note,
    refusal: refusal,
    receipt: receipt ?? this.receipt,
  );
}

/// «Meld fravær» (step 10B, MeldFravaer.html). Reads her timetable once,
/// shows her lessons for the chosen day, and sends one reportAbsence.
///
/// One idempotency key per version of the form: if the network fails and she
/// presses again without changing anything, the server finds the first
/// absence instead of making two. A change makes a new key, since the server
/// refuses the same key for a different absence.
class ReportAbsenceCubit extends Cubit<ReportAbsenceState> {
  ReportAbsenceCubit({
    required StaffData data,
    required StaffActions actions,
    required this.tenantId,
    required this.schoolId,
    required this.staffId,
    DateTime Function()? clock,
    String Function()? newKey,
  }) : _data = data,
       _actions = actions,
       _clock = clock ?? DateTime.now,
       _newKey = newKey ?? newIdempotencyKey,
       super(
         ReportAbsenceState(
           status: ReportStatus.loading,
           dayChoice: DayChoice.tomorrow,
           date: addDays(localDateOf((clock ?? DateTime.now)()), 1),
           span: SpanChoice.wholeDay,
           lastDate: null,
           lessons: const [],
           picked: const {},
           note: '',
           refusal: null,
           receipt: null,
         ),
       );

  final StaffData _data;
  final StaffActions _actions;
  final String tenantId;
  final String schoolId;
  final String staffId;
  final DateTime Function() _clock;
  final String Function() _newKey;

  List<TimetableEntry> _entries = const [];
  String? _key;

  LocalDate get today => localDateOf(_clock());

  /// Reads the timetable. Without it she can still report a whole day.
  Future<void> start() async {
    try {
      _entries = await _data.timetable(
        tenantId: tenantId,
        schoolId: schoolId,
        staffId: staffId,
      );
    } on Object {
      _entries = const [];
    }
    if (isClosed) return;
    emit(
      state.copyWith(
        status: ReportStatus.editing,
        lessons: lessonsOn(_entries, state.date),
      ),
    );
  }

  void chooseDay(DayChoice choice, {LocalDate? date}) {
    if (_busy) return;
    _key = null;
    final day = switch (choice) {
      DayChoice.today => today,
      DayChoice.tomorrow => addDays(today, 1),
      DayChoice.date => date ?? state.date,
    };
    final lastDate = state.lastDate;
    emit(
      state.copyWith(
        status: ReportStatus.editing,
        dayChoice: choice,
        date: day,
        lessons: lessonsOn(_entries, day),
        picked: const {},
        clearLastDate: lastDate != null && lastDate.compareTo(day) < 0,
      ),
    );
  }

  void chooseSpan(SpanChoice span) {
    if (_busy) return;
    _key = null;
    emit(
      state.copyWith(
        status: ReportStatus.editing,
        span: span,
        picked: const {},
        clearLastDate: span != SpanChoice.severalDays,
      ),
    );
  }

  void pickLastDate(LocalDate lastDate) {
    if (_busy) return;
    _key = null;
    emit(
      state.copyWith(
        status: ReportStatus.editing,
        span: SpanChoice.severalDays,
        lastDate: lastDate,
      ),
    );
  }

  /// Taps a lesson in or out, for part of the day.
  void toggleLesson(int index) {
    if (_busy || state.span != SpanChoice.partOfDay) return;
    _key = null;
    final picked = {...state.picked};
    if (!picked.remove(index)) picked.add(index);
    emit(state.copyWith(status: ReportStatus.editing, picked: picked));
  }

  void setNote(String note) {
    if (_busy) return;
    _key = null;
    emit(state.copyWith(status: ReportStatus.editing, note: note));
  }

  bool get _busy =>
      state.status == ReportStatus.sending || state.status == ReportStatus.sent;

  /// The request for what is on screen.
  AbsenceRequest request() {
    final s = state;
    final covered = s.covered;
    final part = s.span == SpanChoice.partOfDay && covered.isNotEmpty;
    final note = s.note.trim();
    return AbsenceRequest(
      date: s.date,
      lastDate: s.span == SpanChoice.severalDays ? s.lastDate : null,
      from: part ? s.lessons[covered.first].startTime : null,
      to: part ? s.lessons[covered.last].endTime : null,
      substituteNote: note.isEmpty ? null : note,
      idempotencyKey: _key ??= _newKey(),
    );
  }

  Future<void> send() async {
    if (_busy || !state.complete) return;
    final request = this.request();
    emit(state.copyWith(status: ReportStatus.sending));
    try {
      final receipt = await _actions.reportAbsence(request);
      if (isClosed) return;
      final refusal = receipt.refusal;
      if (refusal != null) {
        // A refusal changes nothing on the server: a new key for the next try.
        _key = null;
        emit(state.copyWith(status: ReportStatus.refused, refusal: refusal));
      } else {
        emit(state.copyWith(status: ReportStatus.sent, receipt: receipt));
      }
    } on ActionFailure {
      if (!isClosed) emit(state.copyWith(status: ReportStatus.failed));
    }
  }
}
