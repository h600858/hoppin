import 'package:domain/domain.dart';
import 'package:test/test.dart';

void main() {
  group('normalizePhoneNumber', () {
    test('adds +47 to a Norwegian number typed without it', () {
      expect(normalizePhoneNumber('41234567'), '+4741234567');
      expect(normalizePhoneNumber('412 34 567'), '+4741234567');
      expect(normalizePhoneNumber(' 412-34-567 '), '+4741234567');
    });

    test('keeps +47 and turns 0047 into +47', () {
      expect(normalizePhoneNumber('+47 412 34 567'), '+4741234567');
      expect(normalizePhoneNumber('0047 41234567'), '+4741234567');
    });

    test('accepts other countries in E.164', () {
      expect(normalizePhoneNumber('+46 70 123 45 67'), '+46701234567');
    });

    test('rejects what cannot be a mobile number', () {
      expect(normalizePhoneNumber(''), isNull);
      expect(normalizePhoneNumber('1234'), isNull);
      expect(normalizePhoneNumber('+47 4123 456'), isNull);
      expect(normalizePhoneNumber('+47 412 34 5678'), isNull);
      expect(normalizePhoneNumber('abc'), isNull);
      expect(normalizePhoneNumber('+0123456789'), isNull);
    });

    test('accepts the made up numbers in the Bjørkelia seed', () {
      expect(normalizePhoneNumber('00000101'), '+4700000101');
    });
  });
}
