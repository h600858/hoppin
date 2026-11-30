import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:domain/domain.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'innhopp_backend.dart';

/// [AuthService] with Firebase Auth (phone and code) and the linkAccount
/// callable (decisions/0011).
///
/// Phone login works a little differently on the web and on phones:
/// - Web: signInWithPhoneNumber shows an invisible reCAPTCHA and returns a
///   ConfirmationResult. The Auth emulator skips the reCAPTCHA.
/// - Android and iOS: verifyPhoneNumber reports codeSent with a
///   verificationId, and the code is turned into a credential.
/// Both end up in a [CodeRequest], so the cubit and the screens do not care.
///
/// In the emulator no SMS is sent. The code is shown in the Emulator UI
/// (http://127.0.0.1:4000/auth) and in the emulator log.
class FirebaseAuthService implements AuthService {
  FirebaseAuthService({FirebaseAuth? auth, FirebaseFunctions? functions})
    : _auth = auth ?? FirebaseAuth.instance,
      _functions = functions ?? InnhoppBackend.functions;

  final FirebaseAuth _auth;
  final FirebaseFunctions _functions;

  @override
  Future<Session?> currentSession() async {
    final user = _auth.currentUser;
    if (user == null) {
      return null;
    }
    return _sessionOf(user, forceRefresh: false);
  }

  @override
  Future<CodeRequest> sendCode(String phoneNumber) async {
    try {
      if (kIsWeb) {
        final confirmation = await _auth.signInWithPhoneNumber(phoneNumber);
        return CodeRequest(phoneNumber: phoneNumber, handle: confirmation);
      }
      final completer = Completer<CodeRequest>();
      await _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        // Android can read the SMS by itself. We still let the person type
        // the code, so every platform takes the same path.
        verificationCompleted: (_) {},
        verificationFailed: (error) {
          if (!completer.isCompleted) {
            completer.completeError(_failureOf(error));
          }
        },
        codeSent: (verificationId, _) {
          if (!completer.isCompleted) {
            completer.complete(
              CodeRequest(phoneNumber: phoneNumber, handle: verificationId),
            );
          }
        },
        codeAutoRetrievalTimeout: (_) {},
      );
      return completer.future;
    } on FirebaseAuthException catch (error) {
      throw _failureOf(error);
    }
  }

  @override
  Future<void> verifyCode(CodeRequest request, String code) async {
    final handle = request.handle;
    try {
      if (handle is ConfirmationResult) {
        await handle.confirm(code);
      } else if (handle is String) {
        final credential = PhoneAuthProvider.credential(
          verificationId: handle,
          smsCode: code,
        );
        await _auth.signInWithCredential(credential);
      } else {
        throw const AuthFailure(AuthFailureCode.unknown);
      }
    } on FirebaseAuthException catch (error) {
      throw _failureOf(error);
    }
  }

  @override
  Future<LinkResult> linkAccount() async {
    Object? data;
    try {
      final result = await _functions
          .httpsCallable('linkAccount')
          .call<Object?>(<String, Object?>{});
      data = result.data;
    } on FirebaseFunctionsException catch (error) {
      throw AuthFailure(
        error.code == 'unavailable'
            ? AuthFailureCode.network
            : AuthFailureCode.unknown,
      );
    }
    if (data is! Map) {
      throw const AuthFailure(AuthFailureCode.unknown);
    }
    if (data['ok'] == true) {
      final user = _auth.currentUser;
      // The new claims are only in a fresh token.
      final session =
          user == null ? null : await _sessionOf(user, forceRefresh: true);
      if (session == null) {
        throw const AuthFailure(AuthFailureCode.unknown);
      }
      return Linked(session);
    }
    return switch (data['reason']) {
      'ikke_registrert' => const LinkRefused(LinkRefusal.notRegistered),
      'ingen_tilgang' => const LinkRefused(LinkRefusal.noAccess),
      'flere_roller' => const LinkRefused(LinkRefusal.severalRoles),
      _ => throw const AuthFailure(AuthFailureCode.unknown),
    };
  }

  @override
  Future<void> signOut() => _auth.signOut();

  Future<Session?> _sessionOf(User user, {required bool forceRefresh}) async {
    final token = await user.getIdTokenResult(forceRefresh);
    final claims = AuthClaims.fromToken(
      Map<String, Object?>.from(token.claims ?? const <String, Object?>{}),
    );
    return claims == null ? null : Session(uid: user.uid, claims: claims);
  }

  static AuthFailure _failureOf(FirebaseAuthException error) =>
      AuthFailure(switch (error.code) {
        'invalid-phone-number' => AuthFailureCode.invalidPhoneNumber,
        'invalid-verification-code' => AuthFailureCode.invalidCode,
        'too-many-requests' => AuthFailureCode.tooManyAttempts,
        'network-request-failed' => AuthFailureCode.network,
        _ => AuthFailureCode.unknown,
      });
}
