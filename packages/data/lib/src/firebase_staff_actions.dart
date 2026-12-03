import 'package:cloud_functions/cloud_functions.dart';
import 'package:domain/domain.dart';

import 'innhopp_backend.dart';

/// [StaffActions] with the callables in europe-north1 (step 10B).
class FirebaseStaffActions implements StaffActions {
  FirebaseStaffActions({FirebaseFunctions? functions})
    : _functions = functions ?? InnhoppBackend.functions;

  final FirebaseFunctions _functions;

  Future<Map<Object?, Object?>> _call(
    String name,
    Map<String, Object?> data,
  ) async {
    try {
      final result = await _functions.httpsCallable(name).call<Object?>(data);
      final answer = result.data;
      if (answer is! Map) {
        throw const ActionFailure('invalid-response');
      }
      return answer.cast<Object?, Object?>();
    } on FirebaseFunctionsException catch (error) {
      throw ActionFailure(error.code);
    }
  }

  @override
  Future<AbsenceReceipt> reportAbsence(AbsenceRequest request) async =>
      receiptFrom(await _call('reportAbsence', request.toMap()));

  @override
  Future<void> withdrawAbsence(String absenceId) async {
    await _call('withdrawAbsence', {'absenceId': absenceId});
  }
}

/// ReportAbsenceResponse into the domain type. Public for the tests.
AbsenceReceipt receiptFrom(Map<Object?, Object?> answer) {
  final refusal = answer['refusal'];
  final firstDispatchAt = answer['firstDispatchAt'];
  final shiftIds = answer['shiftIds'];
  return AbsenceReceipt(
    refusal:
        refusal == null
            ? null
            : AbsenceRefusal.values.firstWhere(
              (r) => r.value == refusal,
              orElse: () => throw const ActionFailure('invalid-response'),
            ),
    absenceId: answer['absenceId'] as String?,
    shiftIds: shiftIds is List ? shiftIds.cast<String>() : const [],
    firstDispatchAt:
        firstDispatchAt is String ? DateTime.parse(firstDispatchAt) : null,
  );
}
