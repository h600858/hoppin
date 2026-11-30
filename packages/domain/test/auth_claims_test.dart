import 'package:domain/domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

// The same examples as the TypeScript side: shared/fixtures/claims/authClaims.json.

void main() {
  final fixture = readFixture('claims/authClaims.json') as Map<String, Object?>;
  final valid = (fixture['valid'] as List).cast<Map<String, Object?>>();
  final invalid = (fixture['invalid'] as List).cast<Map<String, Object?>>();

  /// The standard keys Firebase always puts in an ID token.
  Map<String, Object?> token(Map<String, Object?> claims) => {
    'iss': 'https://securetoken.google.com/demo-innhopp',
    'sub': 'uid-1',
    'iat': 1795500000,
    'exp': 1795503600,
    'phone_number': '+4700000101',
    'firebase': {'sign_in_provider': 'phone'},
    ...claims,
  };

  group('AuthClaims.fromToken', () {
    for (final (index, claims) in valid.indexed) {
      test('reads valid example $index, next to the standard keys', () {
        final result = AuthClaims.fromToken(token(claims));
        expect(result, isNotNull);
        expect(result!.tenantId, claims['tenantId']);
        expect(result.schoolIds, claims['schoolIds']);
        expect(result.admin, claims['admin']);
      });
    }

    for (final example in invalid) {
      test('rejects: ${example['why']}', () {
        final claims = example['doc'] as Map<String, Object?>;
        expect(
          () => AuthClaims.fromToken(token(claims)),
          throwsFormatException,
        );
      });
    }

    test('gives null for a login that is not linked yet', () {
      expect(AuthClaims.fromToken(token({})), isNull);
    });

    test('tells staff and substitutes apart', () {
      final staff = AuthClaims.fromToken(token(valid[1]));
      final substitute = AuthClaims.fromToken(token(valid[2]));
      expect(
        staff,
        isA<StaffClaims>().having((c) => c.staffId, 'staffId', 'staff-rektor'),
      );
      expect(
        substitute,
        isA<SubstituteClaims>().having(
          (c) => c.substituteId,
          'substituteId',
          'sub-kari',
        ),
      );
    });
  });

  group('Session', () {
    test('knows the role', () {
      final admin = Session(
        uid: 'u1',
        claims: AuthClaims.fromToken(token(valid[1]))!,
      );
      final kari = Session(
        uid: 'u2',
        claims: AuthClaims.fromToken(token(valid[2]))!,
      );
      expect(
        (admin.isStaff, admin.isAdmin, admin.isSubstitute),
        (true, true, false),
      );
      expect(
        (kari.isStaff, kari.isAdmin, kari.isSubstitute),
        (false, false, true),
      );
    });
  });
}
