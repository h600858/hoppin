import '../json/common_fields.dart';
import '../json/field_reader.dart';

/// Who a login is: the custom claims functions set at first login
/// (AuthClaims in common.schema.json, decisions/0009 and 0011).
///
/// The ID token holds more than our claims (iat, sub, phone_number ...), so
/// [AuthClaims.fromToken] picks out our keys first and then checks them like
/// the schema does.
sealed class AuthClaims {
  const AuthClaims({
    required this.tenantId,
    required this.schoolIds,
    required this.admin,
  });

  final String tenantId;
  final List<String> schoolIds;

  /// May use the admin web app for [schoolIds]. Never true for a substitute.
  final bool admin;

  static const _keys = [
    'tenantId',
    'schoolIds',
    'role',
    'staffId',
    'substituteId',
    'admin',
  ];

  /// Null when the token has none of our claims yet (not linked). Throws a
  /// [FormatException] when the claims are there but break the schema.
  static AuthClaims? fromToken(Map<String, Object?> token) {
    final picked = {
      for (final key in _keys)
        if (token[key] != null) key: token[key],
    };
    if (picked.isEmpty) {
      return null;
    }
    return readObject(picked, 'AuthClaims', (r) {
      final role = r.string('role');
      final tenantId = r.documentId('tenantId');
      final schoolIds = r.list(
        'schoolIds',
        readDocumentId,
        minItems: 1,
        unique: true,
      );
      final admin = r.boolean('admin');
      switch (role) {
        case 'staff':
          return StaffClaims(
            tenantId: tenantId,
            schoolIds: schoolIds,
            staffId: r.documentId('staffId'),
            admin: admin,
          );
        case 'substitute':
          if (admin) {
            throw const FormatException(
              'AuthClaims.admin: en vikar er aldri admin',
            );
          }
          return SubstituteClaims(
            tenantId: tenantId,
            schoolIds: schoolIds,
            substituteId: r.documentId('substituteId'),
          );
        default:
          throw FormatException('AuthClaims.role: ukjent rolle', role);
      }
    });
  }
}

final class StaffClaims extends AuthClaims {
  const StaffClaims({
    required super.tenantId,
    required super.schoolIds,
    required this.staffId,
    required super.admin,
  });

  final String staffId;
}

final class SubstituteClaims extends AuthClaims {
  const SubstituteClaims({
    required super.tenantId,
    required super.schoolIds,
    required this.substituteId,
  }) : super(admin: false);

  final String substituteId;
}
