import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:domain/domain.dart';

import 'firestore_codec.dart';

/// [AdminData] from Firestore (step 11B). Every list names the school, so
/// the rules can prove that it returns only what the admin may read.
class FirestoreAdminData implements AdminData {
  FirestoreAdminData({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  Stream<School?> watchSchool(String schoolId) =>
      _one('schools', schoolId, School.fromMap);

  @override
  Stream<SchoolConfig?> watchConfig(String schoolId) =>
      _one('schoolConfigs', schoolId, SchoolConfig.fromMap);

  @override
  Stream<List<Doc<Shift>>> watchShiftsOn(String schoolId, LocalDate date) =>
      _many(
        _db
            .collection('shifts')
            .where('schoolId', isEqualTo: schoolId)
            .where('date', isEqualTo: date.toString()),
        Shift.fromMap,
      );

  @override
  Stream<Doc<Shift>?> watchShift(String shiftId) =>
      _db.collection('shifts').doc(shiftId).snapshots().map((snap) {
        final data = snap.data();
        return data == null
            ? null
            : Doc(snap.id, Shift.fromMap(decodeFirestoreData(data)));
      });

  @override
  Stream<List<Doc<Offer>>> watchOffersOf(String schoolId, String shiftId) =>
      _many(
        _db
            .collection('offers')
            .where('schoolId', isEqualTo: schoolId)
            .where('shiftId', isEqualTo: shiftId),
        Offer.fromMap,
      );

  @override
  Stream<List<Doc<ShiftEvent>>> watchEventsOf(String shiftId) => _many(
    _db.collection('shifts').doc(shiftId).collection('events'),
    ShiftEvent.fromMap,
  );

  @override
  Stream<Absence?> watchAbsence(String absenceId) =>
      _one('absences', absenceId, Absence.fromMap);

  @override
  Stream<List<Doc<Escalation>>> watchOpenEscalations(String schoolId) => _many(
    _db
        .collection('escalations')
        .where('schoolId', isEqualTo: schoolId)
        .where('resolvedAt', isNull: true),
    Escalation.fromMap,
  );

  @override
  Stream<Doc<Escalation>?> watchEscalation(String escalationId) =>
      _db.collection('escalations').doc(escalationId).snapshots().map((snap) {
        final data = snap.data();
        return data == null
            ? null
            : Doc(snap.id, Escalation.fromMap(decodeFirestoreData(data)));
      });

  @override
  Stream<List<Doc<AdminTask>>> watchOpenTasks(String schoolId) => _many(
    _db
        .collection('adminTasks')
        .where('schoolId', isEqualTo: schoolId)
        .where('status', isEqualTo: AdminTaskStatus.open.value),
    AdminTask.fromMap,
  );

  @override
  Stream<List<Doc<Staff>>> watchStaff(String schoolId) => _many(
    _db.collection('staff').where('schoolId', isEqualTo: schoolId),
    Staff.fromMap,
  );

  @override
  Stream<List<Doc<Substitute>>> watchSubstitutes(
    String tenantId,
    String schoolId,
  ) => _many(
    _db
        .collection('substitutes')
        .where('tenantId', isEqualTo: tenantId)
        .where('schoolIds', arrayContains: schoolId),
    Substitute.fromMap,
  );

  Stream<T?> _one<T>(
    String collection,
    String id,
    T Function(Map<Object?, Object?> map) read,
  ) => _db.collection(collection).doc(id).snapshots().map((snap) {
    final data = snap.data();
    return data == null ? null : read(decodeFirestoreData(data));
  });

  static Stream<List<Doc<T>>> _many<T>(
    Query<Map<String, dynamic>> query,
    T Function(Map<Object?, Object?> map) read,
  ) => query.snapshots().map(
    (snap) => [
      for (final doc in snap.docs)
        Doc(doc.id, read(decodeFirestoreData(doc.data()))),
    ],
  );
}
