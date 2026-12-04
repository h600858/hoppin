import 'package:domain/domain.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../substitute/formatting.dart';

enum NeedSpan { wholeDay, hours, severalDays }

enum NeedStatus { editing, sending, refused, failed, sent }

class NewNeedState {
  const NewNeedState({
    required this.status,
    required this.date,
    required this.from,
    required this.to,
    this.staffId,
    this.span = NeedSpan.wholeDay,
    this.lastDate,
    this.note = '',
    this.comment = '',
    this.refusal,
    this.receipt,
  });

  final NeedStatus status;
  final String? staffId;
  final LocalDate date;
  final NeedSpan span;

  /// For [NeedSpan.hours].
  final LocalTime from;
  final LocalTime to;

  /// For [NeedSpan.severalDays].
  final LocalDate? lastDate;
  final String note;
  final String comment;
  final AbsenceRefusal? refusal;
  final AbsenceReceipt? receipt;

  /// Enough to send.
  bool get complete {
    if (staffId == null) return false;
    return switch (span) {
      NeedSpan.wholeDay => true,
      NeedSpan.hours => from.compareTo(to) < 0,
      NeedSpan.severalDays => lastDate != null && lastDate!.compareTo(date) > 0,
    };
  }

  NewNeedState copyWith({
    NeedStatus? status,
    String? staffId,
    LocalDate? date,
    NeedSpan? span,
    LocalTime? from,
    LocalTime? to,
    LocalDate? lastDate,
    bool clearLastDate = false,
    String? note,
    String? comment,
    AbsenceRefusal? refusal,
    AbsenceReceipt? receipt,
  }) => NewNeedState(
    status: status ?? this.status,
    staffId: staffId ?? this.staffId,
    date: date ?? this.date,
    span: span ?? this.span,
    from: from ?? this.from,
    to: to ?? this.to,
    lastDate: clearLastDate ? null : lastDate ?? this.lastDate,
    note: note ?? this.note,
    comment: comment ?? this.comment,
    refusal: refusal,
    receipt: receipt ?? this.receipt,
  );
}

/// «Nytt behov» in admin web (step 11B, decisions/0021, 4a): who is away,
/// the day, and the whole day, from and to, or several days. The server
/// finds the lessons from the timetable, as for the app.
///
/// One idempotency key per filled in form: a retry after a network failure
/// sends the same key, and any change makes a new one.
class NewNeedCubit extends Cubit<NewNeedState> {
  NewNeedCubit({
    required AdminActions actions,
    DateTime Function()? clock,
    String Function()? newKey,
  }) : _actions = actions,
       _newKey = newKey ?? newIdempotencyKey,
       super(
         NewNeedState(
           status: NeedStatus.editing,
           date: localDateOf((clock ?? DateTime.now)()),
           from: LocalTime(8, 0),
           to: LocalTime(12, 0),
         ),
       );

  final AdminActions _actions;
  final String Function() _newKey;
  String? _key;

  bool get _locked =>
      state.status == NeedStatus.sending || state.status == NeedStatus.sent;

  void _edit(NewNeedState next) {
    if (_locked) return;
    _key = null;
    emit(next.copyWith(status: NeedStatus.editing));
  }

  void chooseStaff(String staffId) => _edit(state.copyWith(staffId: staffId));

  void chooseDate(LocalDate date) {
    final last = state.lastDate;
    _edit(
      state.copyWith(
        date: date,
        clearLastDate: last != null && last.compareTo(date) <= 0,
      ),
    );
  }

  void chooseSpan(NeedSpan span) => _edit(state.copyWith(span: span));

  void chooseFrom(LocalTime from) => _edit(state.copyWith(from: from));

  void chooseTo(LocalTime to) => _edit(state.copyWith(to: to));

  void chooseLastDate(LocalDate lastDate) =>
      _edit(state.copyWith(lastDate: lastDate));

  void setNote(String note) => _edit(state.copyWith(note: note));

  void setComment(String comment) => _edit(state.copyWith(comment: comment));

  AdminAbsenceRequest _request() {
    final s = state;
    String? clean(String text) => text.trim().isEmpty ? null : text.trim();
    return AdminAbsenceRequest(
      staffId: s.staffId!,
      absence: AbsenceRequest(
        date: s.date,
        lastDate: s.span == NeedSpan.severalDays ? s.lastDate : null,
        from: s.span == NeedSpan.hours ? s.from : null,
        to: s.span == NeedSpan.hours ? s.to : null,
        substituteNote: clean(s.note),
        idempotencyKey: _key ??= _newKey(),
      ),
      comment: clean(s.comment),
    );
  }

  Future<void> send() async {
    if (_locked || !state.complete) return;
    final request = _request();
    emit(state.copyWith(status: NeedStatus.sending));
    try {
      final receipt = await _actions.createAbsence(request);
      final refusal = receipt.refusal;
      if (refusal != null) {
        // A refusal changes nothing on the server: the next try is new.
        _key = null;
        emit(state.copyWith(status: NeedStatus.refused, refusal: refusal));
        return;
      }
      emit(state.copyWith(status: NeedStatus.sent, receipt: receipt));
    } on ActionFailure {
      emit(state.copyWith(status: NeedStatus.failed));
    }
  }
}
