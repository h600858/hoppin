import 'package:domain/domain.dart';
import 'package:test/test.dart';

void main() {
  test('makes 32 hex characters, different each time', () {
    final keys = {for (var i = 0; i < 100; i++) newIdempotencyKey()};
    expect(keys, hasLength(100));
    for (final key in keys) {
      expect(key, matches(RegExp(r'^[0-9a-f]{32}$')));
    }
  });
}
