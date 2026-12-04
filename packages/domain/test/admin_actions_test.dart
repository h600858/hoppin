import 'package:domain/domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

// The admin requests and enums (step 11B) against callables.json, so the
// Dart side cannot drift from the schema.

Map<String, Object?> _defs() =>
    ((readSchema('callables.json')! as Map)[r'$defs'] as Map)
        .cast<String, Object?>();

List<String> _enumAt(Object? node) {
  // { anyOf: [{ title, enum }, { type: null }] } or { enum }.
  final map = node! as Map;
  if (map['enum'] case final List values) return values.cast<String>();
  for (final option in map['anyOf'] as List) {
    if ((option as Map)['enum'] case final List values) {
      return values.cast<String>();
    }
  }
  throw StateError('no enum');
}

Map _properties(String def) => (_defs()[def]! as Map)['properties'] as Map;

void main() {
  test('ManualAssignmentRefusal has the values of the schema', () {
    expect(
      ManualAssignmentRefusal.values.map((r) => r.value),
      _enumAt(_properties('AssignManuallyResponse')['refusal']),
    );
  });

  test('ConfigRefusal has the values of the schema', () {
    expect(
      ConfigRefusal.values.map((r) => r.value),
      _enumAt(_properties('UpdateSchoolConfigResponse')['refusal']),
    );
  });

  test('InternalSolution has the values of the schema', () {
    expect(
      InternalSolution.values.map((r) => r.value),
      _enumAt(_properties('ResolveEscalationRequest')['resolution']),
    );
  });

  test('a config change is the first valid UpdateSchoolConfigRequest', () {
    final example =
        ((readFixture('callables/callables.json')!
                    as Map)['UpdateSchoolConfigRequest']
                as Map)['valid']
            as List;
    final first = (example.first as Map).cast<String, Object?>();
    final settings = (first['settings']! as Map).cast<String, Object?>();
    final request = ConfigChangeRequest(
      schoolId: first['schoolId']! as String,
      expectedVersion: first['expectedVersion']! as int,
      settings: ConfigSwitches(
        dispatchEnabled: settings['dispatchEnabled']! as bool,
        roleMatch: settings['roleMatch']! as bool,
        timeCollision: settings['timeCollision']! as bool,
        classBlocks: settings['classBlocks']! as bool,
        workingTimeLimits: settings['workingTimeLimits']! as bool,
        alreadyAsked: settings['alreadyAsked']! as bool,
      ),
      reason: first['reason']! as String,
    );
    expect(request.toMap(), first);
  });

  test('an absence from admin is the first valid CreateAbsenceRequest', () {
    final example =
        ((readFixture('callables/callables.json')!
                    as Map)['CreateAbsenceRequest']
                as Map)['valid']
            as List;
    final first = (example.first as Map).cast<String, Object?>();
    final request = AdminAbsenceRequest(
      staffId: 'staff-5a',
      absence: AbsenceRequest(
        date: LocalDate(2026, 11, 19),
        lastDate: null,
        from: null,
        to: null,
        substituteNote: 'Opplegget ligger på pulten.',
        idempotencyKey: 'admin-key-0001',
      ),
      comment: 'Kurs i Bergen',
    );
    expect(request.toMap(), first);
  });

  test('ConfigSwitches.copyWith changes one switch only', () {
    const all = ConfigSwitches(
      dispatchEnabled: true,
      roleMatch: true,
      timeCollision: true,
      classBlocks: true,
      workingTimeLimits: true,
      alreadyAsked: true,
    );
    expect(all.copyWith(dispatchEnabled: false).toMap(), {
      ...all.toMap(),
      'dispatchEnabled': false,
    });
  });
}
