import 'dart:math';

final _random = Random.secure();

/// A fresh key for one answer (ClaimShiftRequest.idempotencyKey): 32 hex
/// characters from a secure random source. Made once per tap, and reused if
/// the same answer is sent again.
String newIdempotencyKey() {
  final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
  return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}
