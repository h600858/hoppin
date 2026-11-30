import 'session.dart';

/// Login with phone number and code, then linking to the register
/// (decisions/0011). The Firebase implementation is FirebaseAuthService in
/// packages/data. Tests use a fake, so no screen or cubit needs Firebase.
abstract interface class AuthService {
  /// The linked login on this device, or null. A login without claims (not
  /// linked yet) also gives null.
  Future<Session?> currentSession();

  /// Sends a code by SMS. [phoneNumber] is E.164, see [normalizePhoneNumber].
  Future<CodeRequest> sendCode(String phoneNumber);

  /// Signs in with the code from the SMS.
  Future<void> verifyCode(CodeRequest request, String code);

  /// Calls linkAccount and refreshes the token so the new claims are there.
  Future<LinkResult> linkAccount();

  Future<void> signOut();
}

/// A code that has been sent. [handle] belongs to the implementation and is
/// passed back unchanged to [AuthService.verifyCode].
class CodeRequest {
  const CodeRequest({required this.phoneNumber, required this.handle});

  final String phoneNumber;
  final Object handle;
}

sealed class LinkResult {
  const LinkResult();
}

final class Linked extends LinkResult {
  const Linked(this.session);

  final Session session;
}

final class LinkRefused extends LinkResult {
  const LinkRefused(this.reason);

  final LinkRefusal reason;
}

/// The reasons in LinkAccountRejected in callables.json.
enum LinkRefusal {
  /// ikke_registrert: the number is not in the register.
  notRegistered,

  /// ingen_tilgang: registered, but no longer active.
  noAccess,

  /// flere_roller: the number belongs to more than one person or role.
  severalRoles,
}

enum AuthFailureCode {
  invalidPhoneNumber,
  invalidCode,
  tooManyAttempts,
  network,
  unknown,
}

/// Every failure from an [AuthService], so callers never see Firebase types.
class AuthFailure implements Exception {
  const AuthFailure(this.code);

  final AuthFailureCode code;

  @override
  String toString() => 'AuthFailure(${code.name})';
}
