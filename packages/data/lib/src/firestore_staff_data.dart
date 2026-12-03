import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:domain/domain.dart';

import 'firestore_codec.dart';

/// [StaffData] from Firestore (step 10B). Every query is shaped so the rules
/// can prove it returns only what she may read: her own absences by staffId,
/// the shifts of one absence by absenceId, and the timetable by tenant and
/// school.
class FirestoreStaffData implements StaffData {
  FirestoreStaffData({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  Stream<Staff?> watchProfile(String staffId) =>
      _db.collection('staff').doc(staffId).snapshots().map((snap) {
        final data = snap.data();
        return data == null ? null : Staff.fromMap(decodeFirestoreData(data));
      });

  @override
  Stream<List<Doc<Absence>>> watchAbsences(String staffId) => _db
      .collection('absences')
      .where('staffId', isEqualTo: staffId)
      .snapshots()
      .map((snap) => _docs(snap, Absence.fromMap));

  @override
  Stream<List<Doc<Shift>>> watchShiftsOf(String absenceId) => _db
      .collection('shifts')
      .where('absenceId', isEqualTo: absenceId)
      .snapshots()
      .map((snap) => _docs(snap, Shift.fromMap));

  @override
  Future<List<TimetableEntry>> timetable({
    required String tenantId,
    required String schoolId,
    required String staffId,
  }) async {
    final snap =
        await _db
            .collection('timetable')
            .where('tenantId', isEqualTo: tenantId)
            .where('schoolId', isEqualTo: schoolId)
            .where('staffId', isEqualTo: staffId)
            .get();
    return [
      for (final doc in snap.docs)
        TimetableEntry.fromMap(decodeFirestoreData(doc.data())),
    ];
  }

  static List<Doc<T>> _docs<T>(
    QuerySnapshot<Map<String, dynamic>> snap,
    T Function(Map<Object?, Object?> map) read,
  ) => [
    for (final doc in snap.docs)
      Doc(doc.id, read(decodeFirestoreData(doc.data()))),
  ];
}
