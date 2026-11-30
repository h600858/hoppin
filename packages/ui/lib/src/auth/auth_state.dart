import 'package:domain/domain.dart';

/// The steps of logging in, as the AuthCubit moves through them:
///
///   AuthChecking -> SignedOut -> SendingCode -> CodeSent -> VerifyingCode
///     -> Linking -> SignedIn
///
/// with NotLinked when the number is not (or no longer) in the register.
/// The screens draw one widget per state, and the router sends SignedIn to
/// the right start page.
sealed class AuthState {
  const AuthState();
}

/// At app start, while the saved login (if any) is read.
final class AuthChecking extends AuthState {
  const AuthChecking();
}

/// Show the phone number step. [error] is set after a failed attempt.
final class SignedOut extends AuthState {
  const SignedOut({this.error});

  final AuthFailureCode? error;
}

final class SendingCode extends AuthState {
  const SendingCode(this.phoneNumber);

  final String phoneNumber;
}

/// Show the code step. [error] is set after a wrong code.
final class CodeSent extends AuthState {
  const CodeSent(this.request, {this.error});

  final CodeRequest request;
  final AuthFailureCode? error;
}

final class VerifyingCode extends AuthState {
  const VerifyingCode(this.request);

  final CodeRequest request;
}

/// Logged in with Firebase, waiting for linkAccount.
final class Linking extends AuthState {
  const Linking();
}

final class SignedIn extends AuthState {
  const SignedIn(this.session);

  final Session session;
}

/// The login could not be linked to a person. The login is signed out again.
final class NotLinked extends AuthState {
  const NotLinked(this.reason);

  final LinkRefusal reason;
}
