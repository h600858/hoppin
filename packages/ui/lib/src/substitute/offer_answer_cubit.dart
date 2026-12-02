import 'dart:async';

import 'package:domain/domain.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Where an offer stands for her, as the offer screen shows it.
enum OfferPhase {
  /// Not answered, still open: yes and no.
  open,

  /// Hers. While the undo window runs, she may undo.
  yours,
  declined,
  undone,

  /// Someone else was first.
  taken,

  /// Ran out, withdrawn, or the shift is no longer needed.
  closed,
}

/// An answer given from the buttons in a push (step 9B). The app opens on the
/// offer and gives the answer as soon as the offer has been read.
enum PushAnswer { yes, no }

/// What is being sent right now.
enum OfferAction { accept, undo, decline }

class OfferDetails {
  const OfferDetails({
    required this.offerId,
    required this.offer,
    required this.shift,
    required this.schoolName,
  });

  final String offerId;
  final Offer offer;
  final Shift shift;

  /// Empty until the school has been read.
  final String schoolName;
}

sealed class OfferAnswerState {
  const OfferAnswerState();
}

final class OfferLoading extends OfferAnswerState {
  const OfferLoading();
}

/// Not among her offers: never sent to her, or not hers.
final class OfferNotFound extends OfferAnswerState {
  const OfferNotFound();
}

final class OfferReady extends OfferAnswerState {
  const OfferReady({
    required this.details,
    required this.phase,
    required this.now,
    required this.undoUntil,
    required this.sending,
    required this.failed,
  });

  final OfferDetails details;
  final OfferPhase phase;
  final DateTime now;

  /// Set while she may undo a yes. Only in [OfferPhase.yours].
  final DateTime? undoUntil;

  /// The answer on its way. The buttons wait meanwhile.
  final OfferAction? sending;

  /// The last answer did not arrive (no network). Pressing again sends the
  /// same answer, with the same idempotency key.
  final bool failed;

  /// When the offer closes. Only while open.
  DateTime? get deadline =>
      phase == OfferPhase.open ? details.offer.expiresAt : null;
}

/// Statuses where the shift has a substitute.
const _filled = {
  ShiftStatus.claimed,
  ShiftStatus.confirmed,
  ShiftStatus.completed,
  ShiftStatus.manuallyAssigned,
};

/// The phase from what Firestore says. Pure, so the rules are easy to read.
OfferPhase phaseOf(Offer offer, Shift shift, String me, DateTime now) {
  final mine =
      shift.assignedSubstituteId == me && _filled.contains(shift.status);
  return switch (offer.status) {
    OfferStatus.accepted => mine ? OfferPhase.yours : OfferPhase.closed,
    OfferStatus.declined => OfferPhase.declined,
    OfferStatus.undone => OfferPhase.undone,
    OfferStatus.superseded => OfferPhase.taken,
    OfferStatus.sent when _filled.contains(shift.status) =>
      mine ? OfferPhase.yours : OfferPhase.taken,
    OfferStatus.sent
        when shift.status == ShiftStatus.offering &&
            now.isBefore(offer.expiresAt) =>
      OfferPhase.open,
    _ => OfferPhase.closed,
  };
}

/// The offer screen (step 9B, sketch 02): yes, no, and undo within the undo
/// window, with a countdown to the deadline.
///
/// Firestore is the truth: the offer, its shift and the school are live
/// streams, so «En annen vikar rakk det først» shows the moment it happens.
/// An answer that has gone through is shown at once, before the stream
/// catches up, so the screen never flickers back to the buttons.
///
/// A yes uses one idempotency key for this screen. If the network fails and
/// she presses again, the server sees the same answer, not a second one.
class OfferAnswerCubit extends Cubit<OfferAnswerState> {
  OfferAnswerCubit({
    required SubstituteData data,
    required SubstituteActions actions,
    required this.substituteId,
    required this.offerId,
    DateTime Function()? clock,
    Stream<void>? ticks,
    String Function()? newKey,
  }) : _data = data,
       _actions = actions,
       _clock = clock ?? DateTime.now,
       _ticks = ticks ?? Stream<void>.periodic(const Duration(seconds: 1)),
       _newKey = newKey ?? newIdempotencyKey,
       super(const OfferLoading());

  final SubstituteData _data;
  final SubstituteActions _actions;
  final String substituteId;
  final String offerId;
  final DateTime Function() _clock;
  final Stream<void> _ticks;
  final String Function() _newKey;

  Doc<Offer>? _offer;
  Shift? _shift;
  String _schoolName = '';
  bool _offersRead = false;

  String? _key;
  DateTime? _undoUntil;
  OfferAction? _sending;
  bool _failed = false;

  /// After an answer went through: the phase to show while Firestore still
  /// says one of [_staleFor], the phases from before the answer.
  OfferPhase? _expected;
  Set<OfferPhase> _staleFor = const {};

  PushAnswer? _pushAnswer;

  StreamSubscription<Object?>? _offerSub;
  StreamSubscription<Object?>? _shiftSub;
  StreamSubscription<Object?>? _schoolSub;
  StreamSubscription<Object?>? _tickSub;

  /// Starts listening, and tells the server she has seen the offer, which
  /// stops the SMS fallback. [answer] comes from a button in a push.
  void start({PushAnswer? answer}) {
    _pushAnswer = answer;
    unawaited(_actions.markOpened(offerId).catchError((Object _) {}));
    _offerSub = _data
        .watchOffers(substituteId)
        .listen(
          (offers) {
            _offersRead = true;
            final matching = offers.where((o) => o.id == offerId);
            _offer = matching.isEmpty ? null : matching.first;
            final offer = _offer;
            if (offer != null && _shiftSub == null) {
              _followShift(offer.data.shiftId);
            }
            _emit();
          },
          onError: (Object _) {
            _offersRead = true;
            _emit();
          },
        );
    _tickSub = _ticks.listen((_) => _emit());
  }

  void _followShift(String shiftId) {
    _shiftSub = _data.watchShift(shiftId).listen((shift) {
      _shift = shift?.data;
      final schoolId = shift?.data.schoolId;
      if (schoolId != null && _schoolSub == null) {
        _schoolSub = _data.watchSchool(schoolId).listen((school) {
          _schoolName = school?.name ?? '';
          _emit();
        }, onError: (Object _) {});
      }
      _emit();
    }, onError: (Object _) {});
  }

  /// Yes. Also a second press after a failure, with the same key.
  Future<void> accept() async {
    if (!_canSend(OfferPhase.open)) return;
    final key = _key ??= _newKey();
    await _send(OfferAction.accept, () async {
      final result = await _actions.claim(offerId, idempotencyKey: key);
      switch (result) {
        case ClaimAccepted(:final undoUntil):
          _undoUntil = undoUntil;
          _expect(OfferPhase.yours, over: {OfferPhase.open});
        case ClaimRejected(reason: ClaimRejection.alreadyTaken):
          _expect(OfferPhase.taken, over: {OfferPhase.open});
        case ClaimRejected():
          _expect(OfferPhase.closed, over: {OfferPhase.open});
      }
    });
  }

  /// Undo a yes, within the undo window.
  Future<void> undo() async {
    if (!_canSend(OfferPhase.yours) || _undoUntil == null) return;
    await _send(OfferAction.undo, () async {
      final undone = await _actions.undo(offerId);
      if (undone) {
        // Firestore may not even show the yes yet.
        _expect(OfferPhase.undone, over: {OfferPhase.open, OfferPhase.yours});
      }
      // Too late or not: the undo window is over either way.
      _undoUntil = null;
    });
  }

  Future<void> decline(DeclineReason reason) async {
    if (!_canSend(OfferPhase.open)) return;
    await _send(OfferAction.decline, () async {
      await _actions.decline(offerId, reason);
      _expect(OfferPhase.declined, over: {OfferPhase.open});
    });
  }

  bool _canSend(OfferPhase phase) {
    final current = state;
    return current is OfferReady &&
        current.phase == phase &&
        current.sending == null;
  }

  Future<void> _send(OfferAction action, Future<void> Function() call) async {
    _sending = action;
    _failed = false;
    _emit();
    try {
      await call();
    } on ActionFailure {
      _failed = true;
    } finally {
      _sending = null;
      _emit();
    }
  }

  void _expect(OfferPhase phase, {required Set<OfferPhase> over}) {
    _expected = phase;
    _staleFor = over;
  }

  void _emit() {
    if (isClosed) return;
    final offer = _offer;
    final shift = _shift;
    if (offer == null) {
      emit(_offersRead ? const OfferNotFound() : const OfferLoading());
      return;
    }
    if (shift == null) {
      emit(const OfferLoading());
      return;
    }
    final now = _clock();
    var phase = phaseOf(offer.data, shift, substituteId, now);
    final expected = _expected;
    if (expected != null && _staleFor.contains(phase)) {
      phase = expected;
    }
    final undoUntil = _undoUntil;
    final canUndo =
        phase == OfferPhase.yours &&
        undoUntil != null &&
        now.isBefore(undoUntil);
    emit(
      OfferReady(
        details: OfferDetails(
          offerId: offerId,
          offer: offer.data,
          shift: shift,
          schoolName: _schoolName,
        ),
        phase: phase,
        now: now,
        undoUntil: canUndo ? undoUntil : null,
        sending: _sending,
        failed: _failed,
      ),
    );
    _answerFromPush(phase);
  }

  /// A button in the push: answer once, as soon as the offer is open.
  void _answerFromPush(OfferPhase phase) {
    final answer = _pushAnswer;
    if (answer == null || _sending != null) return;
    if (phase != OfferPhase.open) {
      // Taken or closed before she pressed: the screen tells her.
      _pushAnswer = null;
      return;
    }
    _pushAnswer = null;
    unawaited(
      answer == PushAnswer.yes ? accept() : decline(DeclineReason.cannot),
    );
  }

  @override
  Future<void> close() async {
    // Every cancel is asked for at once, so the tick timer stops right away.
    await Future.wait([
      for (final sub in [_tickSub, _offerSub, _shiftSub, _schoolSub])
        if (sub != null) sub.cancel(),
    ]);
    return super.close();
  }
}
