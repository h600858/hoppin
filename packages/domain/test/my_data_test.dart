import 'package:domain/domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

// MyData against the MyDataResponse examples in
// shared/fixtures/callables/callables.json, the same ones the functions
// check their answer against.

void main() {
  final fixtures =
      (readFixture('callables/callables.json')
              as Map<String, Object?>)['MyDataResponse']
          as Map<String, Object?>;
  final valid = (fixtures['valid'] as List).cast<Map<String, Object?>>();
  final invalid = (fixtures['invalid'] as List).cast<Map<String, Object?>>();

  test('reads the full example', () {
    final data = MyData.fromMap(valid.first);
    expect(data.profile.name, isNotEmpty);
    expect(data.stats, isNotNull);
    expect(data.offers.single.status, OfferStatus.accepted);
    expect(data.offers.single.shift.classNames, ['5A']);
    expect(data.offers.single.shift.subjects, [
      Subject.norsk,
      Subject.matematikk,
    ]);
    expect(data.assignments.single.source, AssignmentSource.offer);
    expect(data.availability.single.kind, AvailabilityKind.unavailable);
    expect(data.messages.single.channel, Channel.sms);
    expect(data.notAsked.single.why, 'Er opptatt i tidsrommet');
  });

  test('reads a new substitute without stats or history', () {
    final data = MyData.fromMap(valid[1]);
    expect(data.stats, isNull);
    expect(data.offers, isEmpty);
    expect(data.notAsked, isEmpty);
  });

  for (final example in invalid) {
    test('rejects: ${example['why']}', () {
      expect(
        () => MyData.fromMap(example['doc'] as Map<String, Object?>),
        throwsFormatException,
      );
    });
  }
}
