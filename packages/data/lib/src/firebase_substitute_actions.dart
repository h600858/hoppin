import 'package:cloud_functions/cloud_functions.dart';
import 'package:domain/domain.dart';

import 'innhopp_backend.dart';

/// [SubstituteActions] with the callables in europe-north1 (step 9). Each
/// answer is checked against callables.json on the server; here it is read
/// back into domain types.
class FirebaseSubstituteActions implements SubstituteActions {
  FirebaseSubstituteActions({FirebaseFunctions? functions})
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
  Future<ClaimResult> claim(
    String offerId, {
    required String idempotencyKey,
  }) async {
    final answer = await _call('claimShift', {
      'offerId': offerId,
      'idempotencyKey': idempotencyKey,
    });
    if (answer['ok'] == true) {
      return ClaimAccepted(DateTime.parse(answer['undoUntil']! as String));
    }
    return ClaimRejected(
      ClaimRejection.values.firstWhere(
        (r) => r.value == answer['reason'],
        orElse: () => throw const ActionFailure('invalid-response'),
      ),
    );
  }

  @override
  Future<bool> undo(String offerId) async =>
      (await _call('undoClaim', {'offerId': offerId}))['ok'] == true;

  @override
  Future<void> decline(String offerId, DeclineReason reason) async {
    await _call('declineOffer', {'offerId': offerId, 'reason': reason.value});
  }

  @override
  Future<void> markOpened(String offerId) async {
    await _call('markOfferOpened', {'offerId': offerId});
  }

  @override
  Future<PreferencesRefusal?> updatePreferences(
    SubstitutePreferences preferences,
  ) async {
    final answer = await _call('updatePreferences', {
      'preferences': preferences.toMap(),
    });
    if (answer['ok'] == true) {
      return null;
    }
    return PreferencesRefusal.values.firstWhere(
      (r) => r.value == answer['refusal'],
      orElse: () => throw const ActionFailure('invalid-response'),
    );
  }

  @override
  Future<UnavailableResult> setUnavailable(
    DateTime startsAt,
    DateTime endsAt,
  ) async {
    final answer = await _call('setUnavailable', {
      'startsAt': startsAt.toUtc().toIso8601String(),
      'endsAt': endsAt.toUtc().toIso8601String(),
    });
    final refusal = answer['refusal'];
    return UnavailableResult(
      refusal:
          refusal == null
              ? null
              : UnavailableRefusal.values.firstWhere(
                (r) => r.value == refusal,
                orElse: () => throw const ActionFailure('invalid-response'),
              ),
      availabilityId: answer['availabilityId'] as String?,
      declinedOfferIds: _strings(answer['declinedOfferIds']),
      conflictingShiftIds: _strings(answer['conflictingShiftIds']),
    );
  }

  @override
  Future<bool> removeUnavailable(String availabilityId) async =>
      (await _call('removeUnavailable', {
        'availabilityId': availabilityId,
      }))['removed'] ==
      true;

  @override
  Future<MyData> myData() async => MyData.fromMap(await _call('myData', {}));

  static List<String> _strings(Object? value) =>
      value is List ? value.cast<String>() : const [];
}
