import 'package:bloc_test/bloc_test.dart';
import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

// The contract for AuthCubit (step 6). Every path through the login, with a
// fake AuthService instead of Firebase.

const _request = CodeRequest(
  phoneNumber: '+4741234567',
  handle: 'verification-1',
);

void main() {
  late FakeAuthService service;

  setUp(() => service = FakeAuthService());

  group('start', () {
    blocTest<AuthCubit, AuthState>(
      'shows the phone step when nobody is logged in',
      build: () => AuthCubit(service),
      act: (cubit) => cubit.start(),
      expect: () => [isA<SignedOut>().having((s) => s.error, 'error', isNull)],
    );

    blocTest<AuthCubit, AuthState>(
      'goes straight in when the device has a linked login',
      build: () => AuthCubit(service..session = staffSession()),
      act: (cubit) => cubit.start(),
      expect:
          () => [
            isA<SignedIn>().having((s) => s.session.isStaff, 'isStaff', true),
          ],
    );
  });

  group('sendCode', () {
    blocTest<AuthCubit, AuthState>(
      'normalises the number and sends the code',
      build: () => AuthCubit(service),
      act: (cubit) => cubit.sendCode('412 34 567'),
      expect:
          () => [
            isA<SendingCode>().having(
              (s) => s.phoneNumber,
              'phoneNumber',
              '+4741234567',
            ),
            isA<CodeSent>().having(
              (s) => s.request.phoneNumber,
              'phoneNumber',
              '+4741234567',
            ),
          ],
      verify: (_) => expect(service.calls, ['sendCode +4741234567']),
    );

    blocTest<AuthCubit, AuthState>(
      'stops at the phone step for something that is not a number, without calling the service',
      build: () => AuthCubit(service),
      act: (cubit) => cubit.sendCode('1234'),
      expect:
          () => [
            isA<SignedOut>().having(
              (s) => s.error,
              'error',
              AuthFailureCode.invalidPhoneNumber,
            ),
          ],
      verify: (_) => expect(service.calls, isEmpty),
    );

    blocTest<AuthCubit, AuthState>(
      'goes back to the phone step with the error when sending fails',
      build:
          () => AuthCubit(
            service
              ..sendCodeFailure = const AuthFailure(
                AuthFailureCode.tooManyAttempts,
              ),
          ),
      act: (cubit) => cubit.sendCode('41234567'),
      expect:
          () => [
            isA<SendingCode>(),
            isA<SignedOut>().having(
              (s) => s.error,
              'error',
              AuthFailureCode.tooManyAttempts,
            ),
          ],
    );
  });

  group('verifyCode', () {
    blocTest<AuthCubit, AuthState>(
      'logs in and links with the right code',
      build: () => AuthCubit(service),
      seed: () => const CodeSent(_request),
      act: (cubit) => cubit.verifyCode(' 123456 '),
      expect:
          () => [
            isA<VerifyingCode>(),
            isA<Linking>(),
            isA<SignedIn>().having(
              (s) => s.session.isSubstitute,
              'isSubstitute',
              true,
            ),
          ],
      verify:
          (_) => expect(service.calls, ['verifyCode 123456', 'linkAccount']),
    );

    blocTest<AuthCubit, AuthState>(
      'keeps the code step with an error for a wrong code',
      build: () => AuthCubit(service),
      seed: () => const CodeSent(_request),
      act: (cubit) => cubit.verifyCode('000000'),
      expect:
          () => [
            isA<VerifyingCode>(),
            isA<CodeSent>()
                .having((s) => s.error, 'error', AuthFailureCode.invalidCode)
                .having(
                  (s) => s.request.phoneNumber,
                  'phoneNumber',
                  '+4741234567',
                ),
          ],
      verify: (_) => expect(service.calls, ['verifyCode 000000']),
    );

    blocTest<AuthCubit, AuthState>(
      'signs the login out again when the number is not registered',
      build:
          () => AuthCubit(
            service..linkResult = const LinkRefused(LinkRefusal.notRegistered),
          ),
      seed: () => const CodeSent(_request),
      act: (cubit) => cubit.verifyCode('123456'),
      expect:
          () => [
            isA<VerifyingCode>(),
            isA<Linking>(),
            isA<NotLinked>().having(
              (s) => s.reason,
              'reason',
              LinkRefusal.notRegistered,
            ),
          ],
      verify:
          (_) => expect(service.calls, [
            'verifyCode 123456',
            'linkAccount',
            'signOut',
          ]),
    );

    blocTest<AuthCubit, AuthState>(
      'signs out and shows the error when linking fails',
      build:
          () => AuthCubit(
            service..linkFailure = const AuthFailure(AuthFailureCode.network),
          ),
      seed: () => const CodeSent(_request),
      act: (cubit) => cubit.verifyCode('123456'),
      expect:
          () => [
            isA<VerifyingCode>(),
            isA<Linking>(),
            isA<SignedOut>().having(
              (s) => s.error,
              'error',
              AuthFailureCode.network,
            ),
          ],
      verify: (_) => expect(service.calls.last, 'signOut'),
    );

    blocTest<AuthCubit, AuthState>(
      'does nothing when no code has been sent',
      build: () => AuthCubit(service),
      seed: () => const SignedOut(),
      act: (cubit) => cubit.verifyCode('123456'),
      expect: () => <AuthState>[],
      verify: (_) => expect(service.calls, isEmpty),
    );
  });

  group('changeNumber and signOut', () {
    blocTest<AuthCubit, AuthState>(
      'changeNumber goes back to the phone step',
      build: () => AuthCubit(service),
      seed: () => const CodeSent(_request),
      act: (cubit) => cubit.changeNumber(),
      expect: () => [isA<SignedOut>()],
    );

    blocTest<AuthCubit, AuthState>(
      'signOut signs out and shows the phone step',
      build: () => AuthCubit(service),
      seed: () => SignedIn(substituteSession()),
      act: (cubit) => cubit.signOut(),
      expect: () => [isA<SignedOut>()],
      verify: (_) => expect(service.calls, ['signOut']),
    );
  });
}
