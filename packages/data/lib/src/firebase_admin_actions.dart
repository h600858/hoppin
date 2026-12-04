import 'package:cloud_functions/cloud_functions.dart';
import 'package:domain/domain.dart';

import 'firebase_staff_actions.dart' show receiptFrom;
import 'innhopp_backend.dart';

/// [AdminActions] with the callables in europe-north1 (step 11B).
class FirebaseAdminActions implements AdminActions {
  FirebaseAdminActions({FirebaseFunctions? functions})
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
  Future<ManualAssignmentRefusal?> assignManually({
    required String shiftId,
    required String substituteId,
  }) async => assignmentRefusalFrom(
    await _call('assignManually', {
      'shiftId': shiftId,
      'substituteId': substituteId,
    }),
  );

  @override
  Future<bool> sendNewWave(String shiftId) async =>
      _flag(await _call('sendNewWave', {'shiftId': shiftId}), 'sent');

  @override
  Future<bool> resolveEscalation(
    String shiftId,
    InternalSolution solution,
  ) async => _flag(
    await _call('resolveEscalation', {
      'shiftId': shiftId,
      'resolution': solution.value,
    }),
    'resolved',
  );

  @override
  Future<ConfigRefusal?> updateSchoolConfig(
    ConfigChangeRequest request,
  ) async =>
      configRefusalFrom(await _call('updateSchoolConfig', request.toMap()));

  @override
  Future<AbsenceReceipt> createAbsence(AdminAbsenceRequest request) async =>
      receiptFrom(await _call('createAbsence', request.toMap()));

  @override
  Future<bool> closeAdminTask(String taskId) async =>
      _flag(await _call('closeAdminTask', {'taskId': taskId}), 'closed');

  static bool _flag(Map<Object?, Object?> answer, String key) {
    final value = answer[key];
    if (value is! bool) throw const ActionFailure('invalid-response');
    return value;
  }
}

T _wire<T extends WireEnum>(List<T> values, Object? value) => values.firstWhere(
  (v) => v.value == value,
  orElse: () => throw const ActionFailure('invalid-response'),
);

/// AssignManuallyResponse into the domain type. Public for the tests.
ManualAssignmentRefusal? assignmentRefusalFrom(Map<Object?, Object?> answer) {
  if (answer['assigned'] == true) return null;
  return _wire(ManualAssignmentRefusal.values, answer['refusal']);
}

/// UpdateSchoolConfigResponse into the domain type. Public for the tests.
ConfigRefusal? configRefusalFrom(Map<Object?, Object?> answer) {
  if (answer['ok'] == true) return null;
  return _wire(ConfigRefusal.values, answer['refusal']);
}
