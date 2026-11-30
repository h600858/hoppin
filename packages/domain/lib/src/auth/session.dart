import 'auth_claims.dart';

/// A login that is linked to a person in the register.
class Session {
  const Session({required this.uid, required this.claims});

  /// The Firebase Auth user ID.
  final String uid;
  final AuthClaims claims;

  bool get isSubstitute => claims is SubstituteClaims;
  bool get isStaff => claims is StaffClaims;
  bool get isAdmin => claims.admin;
}
