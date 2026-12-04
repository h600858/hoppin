import 'package:data/data.dart';
import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

// The answers from the admin callables read into the domain (step 11B).

void main() {
  test('assigned, or why not', () {
    expect(assignmentRefusalFrom({'assigned': true, 'refusal': null}), isNull);
    expect(
      assignmentRefusalFrom({'assigned': false, 'refusal': 'not_open'}),
      ManualAssignmentRefusal.notOpen,
    );
    expect(
      assignmentRefusalFrom({'assigned': false, 'refusal': 'claimed'}),
      ManualAssignmentRefusal.claimed,
    );
    expect(
      assignmentRefusalFrom({
        'assigned': false,
        'refusal': 'police_certificate',
      }),
      ManualAssignmentRefusal.policeCertificate,
    );
  });

  test('saved, or why not', () {
    expect(
      configRefusalFrom({'ok': true, 'refusal': null, 'version': 4}),
      isNull,
    );
    expect(
      configRefusalFrom({
        'ok': false,
        'refusal': 'stale_version',
        'version': null,
      }),
      ConfigRefusal.staleVersion,
    );
  });

  test('an unknown refusal is a broken answer', () {
    expect(
      () => assignmentRefusalFrom({'assigned': false, 'refusal': 'nei'}),
      throwsA(isA<ActionFailure>()),
    );
    expect(
      () => configRefusalFrom({'ok': false, 'refusal': 'nei'}),
      throwsA(isA<ActionFailure>()),
    );
  });
}
