import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:domain/domain.dart';

import 'firestore_codec.dart';

/// [SubstituteData] from Firestore, as live streams (step 9).
///
/// Every query is shaped so the rules can prove it only returns what she may
/// read. Offers in particular need `status in [...]` without "queued": the
/// rules deny queued offers, and Firestore refuses a query it cannot prove.
class FirestoreSubstituteData implements SubstituteData {
  FirestoreSubstituteData({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Every offer status except queued, as in the rules.
  static final _visible = [
    for (final status in OfferStatus.values)
      if (status != OfferStatus.queued) status.value,
  ];

  @override
  Stream<List<Doc<Offer>>> watchOffers(String substituteId) => _db
      .collection('offers')
      .where('substituteId', isEqualTo: substituteId)
      .where('status', whereIn: _visible)
      .snapshots()
      .map((snap) => _docs(snap, Offer.fromMap));

  @override
  Stream<Doc<Shift>?> watchShift(String shiftId) => _db
      .collection('shifts')
      .doc(shiftId)
      .snapshots()
      .map((snap) => _doc(snap, Shift.fromMap))
      // No offer or assignment any more: the rules deny, and that is "none".
      .handleError((Object _) {}, test: _isPermissionDenied);

  @override
  Stream<List<Doc<Assignment>>> watchAssignments(String substituteId) => _db
      .collection('assignments')
      .where('substituteId', isEqualTo: substituteId)
      .snapshots()
      .map((snap) => _docs(snap, Assignment.fromMap));

  @override
  Stream<List<Doc<Availability>>> watchAvailability(String substituteId) => _db
      .collection('availability')
      .where('substituteId', isEqualTo: substituteId)
      .snapshots()
      .map((snap) => _docs(snap, Availability.fromMap));

  @override
  Stream<Substitute?> watchProfile(String substituteId) => _db
      .collection('substitutes')
      .doc(substituteId)
      .snapshots()
      .map((snap) => _doc(snap, Substitute.fromMap)?.data);

  @override
  Stream<SubstituteStats?> watchStats(String substituteId) => _db
      .collection('substituteStats')
      .doc(substituteId)
      .snapshots()
      .map((snap) => _doc(snap, SubstituteStats.fromMap)?.data);

  @override
  Stream<School?> watchSchool(String schoolId) => _db
      .collection('schools')
      .doc(schoolId)
      .snapshots()
      .map((snap) => _doc(snap, School.fromMap)?.data);

  static bool _isPermissionDenied(Object? error) =>
      error is FirebaseException && error.code == 'permission-denied';

  static Doc<T>? _doc<T>(
    DocumentSnapshot<Map<String, dynamic>> snap,
    T Function(Map<Object?, Object?> map) read,
  ) {
    final data = snap.data();
    return data == null ? null : Doc(snap.id, read(decodeFirestoreData(data)));
  }

  static List<Doc<T>> _docs<T>(
    QuerySnapshot<Map<String, dynamic>> snap,
    T Function(Map<Object?, Object?> map) read,
  ) => [
    for (final doc in snap.docs)
      Doc(doc.id, read(decodeFirestoreData(doc.data()))),
  ];
}
