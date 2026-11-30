import 'package:domain/domain.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'auth_state.dart';

/// Logging in, step by step (decisions/0011). The screens call these methods
/// and draw the state; the router listens and sends SignedIn to the right
/// start page. All Firebase work is behind [AuthService], so the cubit is
/// tested with a fake.
class AuthCubit extends Cubit<AuthState> {
  AuthCubit(this._service) : super(const AuthChecking());

  final AuthService _service;

  // TODO(Eirik): skriv inn metodene fra gjennomgangen i chatten (steg 6):
  // start, sendCode, verifyCode, changeNumber, signOut og _link.

  /// At app start: already linked on this device, or the phone step.
  /// At app start: already linked on this device, or the phone step.
  Future<void> start() async {
    final session = await _service.currentSession();
    emit(session == null ? const SignedOut() : SignedIn(session));
  }

  /// The phone number step. What the person typed is normalised first, so
  /// "412 34 567" works.
  Future<void> sendCode(String input) async {
    final phoneNumber = normalizePhoneNumber(input);
    if (phoneNumber == null) {
      emit(const SignedOut(error: AuthFailureCode.invalidPhoneNumber));
      return;
    }
    emit(SendingCode(phoneNumber));
    try {
      final request = await _service.sendCode(phoneNumber);
      emit(CodeSent(request));
    } on AuthFailure catch (failure) {
      emit(SignedOut(error: failure.code));
    }
  }

  /// The code step. A wrong code keeps the code step, with an error. A right
  /// code goes straight on to linking.
  Future<void> verifyCode(String code) async {
    final current = state;
    if (current is! CodeSent) {
      return;
    }
    emit(VerifyingCode(current.request));
    try {
      await _service.verifyCode(current.request, code.trim());
    } on AuthFailure catch (failure) {
      emit(CodeSent(current.request, error: failure.code));
      return;
    }
    await _link();
  }

  /// Back to the phone step, for example to fix a wrong number.
  void changeNumber() => emit(const SignedOut());

  Future<void> signOut() async {
    await _service.signOut();
    emit(const SignedOut());
  }

  /// After a login that was not linked, the Firebase login is signed out
  /// again, so the app never holds a login without claims.
  Future<void> _link() async {
    emit(const Linking());
    try {
      final result = await _service.linkAccount();
      switch (result) {
        case Linked(:final session):
          emit(SignedIn(session));
        case LinkRefused(:final reason):
          await _service.signOut();
          emit(NotLinked(reason));
      }
    } on AuthFailure catch (failure) {
      await _service.signOut();
      emit(SignedOut(error: failure.code));
    }
  }
}
