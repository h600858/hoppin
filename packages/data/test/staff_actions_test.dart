import 'package:data/data.dart';
import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

// The answers from reportAbsence read into the domain (step 10B), with the
// valid examples from shared/fixtures/callables/callables.json.

void main() {
  test('a receipt', () {
    final receipt = receiptFrom({
      'ok': true,
      'refusal': null,
      'absenceId': 'abs_3f2a9c0d1e4b5a6c7d8e',
      'shiftIds': ['abs_3f2a9c0d1e4b5a6c7d8e_2026-11-19_laerer'],
      'firstDispatchAt': '2026-11-19T05:30:00.000Z',
    });
    expect(receipt.refusal, isNull);
    expect(receipt.absenceId, 'abs_3f2a9c0d1e4b5a6c7d8e');
    expect(receipt.shiftIds, hasLength(1));
    expect(receipt.firstDispatchAt, DateTime.utc(2026, 11, 19, 5, 30));
  });

  test('a refusal', () {
    final receipt = receiptFrom({
      'ok': false,
      'refusal': 'note_sensitive',
      'absenceId': null,
      'shiftIds': <String>[],
      'firstDispatchAt': null,
    });
    expect(receipt.refusal, AbsenceRefusal.noteSensitive);
    expect(receipt.firstDispatchAt, isNull);
  });

  test('an unknown refusal is a broken answer', () {
    expect(
      () =>
          receiptFrom({'ok': false, 'refusal': 'syk', 'shiftIds': <String>[]}),
      throwsA(isA<ActionFailure>()),
    );
  });

  test('the request as callables.json has it', () {
    final request = AbsenceRequest(
      date: LocalDate(2026, 11, 19),
      lastDate: null,
      from: LocalTime(10, 0),
      to: LocalTime(12, 0),
      substituteNote: 'Opplegget ligger på pulten.',
      idempotencyKey: 'R4nd0mK3y-1',
    );
    expect(request.toMap(), {
      'date': '2026-11-19',
      'lastDate': null,
      'from': '10:00',
      'to': '12:00',
      'substituteNote': 'Opplegget ligger på pulten.',
      'idempotencyKey': 'R4nd0mK3y-1',
    });
  });
}
