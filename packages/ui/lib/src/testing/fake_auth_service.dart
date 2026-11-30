import 'package:domain/domain.dart';

/// An [AuthService] for tests, with no Firebase. Set the fields to choose
/// what happens; [calls] records what was asked, in order.
class FakeAuthService implements AuthService {
  FakeAuthService({
    this.session,
    this.rightCode = '123456',
    LinkResult? linkResult,
  }) : linkResult = linkResult ?? Linked(substituteSession());

  /// What [currentSession] returns.
  Session? session;

  /// When set, [sendCode] throws it.
  AuthFailure? sendCodeFailure;

  /// The code [verifyCode] accepts. Any other gives invalidCode.
  String rightCode;

  /// What [linkAccount] returns, unless [linkFailure] is set.
  LinkResult linkResult;
  AuthFailure? linkFailure;

  final List<String> calls = [];

  @override
  Future<Session?> currentSession() async {
    calls.add('currentSession');
    return session;
  }

  @override
  Future<CodeRequest> sendCode(String phoneNumber) async {
    calls.add('sendCode $phoneNumber');
    final failure = sendCodeFailure;
    if (failure != null) throw failure;
    return CodeRequest(phoneNumber: phoneNumber, handle: 'verification-1');
  }

  @override
  Future<void> verifyCode(CodeRequest request, String code) async {
    calls.add('verifyCode $code');
    if (code != rightCode) {
      throw const AuthFailure(AuthFailureCode.invalidCode);
    }
  }

  @override
  Future<LinkResult> linkAccount() async {
    calls.add('linkAccount');
    final failure = linkFailure;
    if (failure != null) throw failure;
    return linkResult;
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
  }
}

/// Kari, a substitute at Bjørkelia.
Session substituteSession() => const Session(
  uid: 'uid-kari',
  claims: SubstituteClaims(
    tenantId: 'fjellvik',
    schoolIds: ['bjorkelia'],
    substituteId: 'sub-kari',
  ),
);

/// Anne (5A), or the principal with [admin].
Session staffSession({bool admin = false}) => Session(
  uid: admin ? 'uid-rektor' : 'uid-anne',
  claims: StaffClaims(
    tenantId: 'fjellvik',
    schoolIds: const ['bjorkelia'],
    staffId: admin ? 'staff-rektor' : 'staff-5a',
    admin: admin,
  ),
);
