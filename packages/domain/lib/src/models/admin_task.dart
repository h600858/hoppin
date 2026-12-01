import '../enums.dart';
import '../json/common_fields.dart';
import '../json/field_reader.dart';

/// Something a person at the school must decide, because the system should
/// not (decisions/0010). New situations become new kinds.
/// Collection: adminTasks.
class AdminTask {
  const AdminTask({
    required this.tenantId,
    required this.schoolId,
    required this.kind,
    required this.status,
    required this.absenceId,
    required this.shiftId,
    required this.staffId,
    required this.substituteId,
    required this.escalationId,
    required this.createdAt,
    required this.resolvedAt,
    required this.resolvedBy,
  });

  factory AdminTask.fromMap(Map<Object?, Object?> map) => readObject(
    map,
    'AdminTask',
    (r) => AdminTask(
      tenantId: r.documentId('tenantId'),
      schoolId: r.documentId('schoolId'),
      kind: r.enumValue('kind', AdminTaskKind.values),
      status: r.enumValue('status', AdminTaskStatus.values),
      absenceId: r.documentIdOrNull('absenceId'),
      shiftId: r.documentIdOrNull('shiftId'),
      staffId: r.documentIdOrNull('staffId'),
      substituteId: r.documentIdOrNull('substituteId'),
      escalationId: r.documentIdOrNull('escalationId'),
      createdAt: r.instant('createdAt'),
      resolvedAt: r.instantOrNull('resolvedAt'),
      resolvedBy: r.documentIdOrNull('resolvedBy'),
    ),
  );

  final String tenantId;
  final String schoolId;
  final AdminTaskKind kind;
  final AdminTaskStatus status;
  final String? absenceId;
  final String? shiftId;
  final String? staffId;
  final String? substituteId;

  /// The escalations document, for kind escalation.
  final String? escalationId;
  final DateTime createdAt;
  final DateTime? resolvedAt;

  /// The staffId of the admin who closed the task.
  final String? resolvedBy;

  Map<String, Object?> toMap() => {
    'tenantId': tenantId,
    'schoolId': schoolId,
    'kind': kind.value,
    'status': status.value,
    'absenceId': absenceId,
    'shiftId': shiftId,
    'staffId': staffId,
    'substituteId': substituteId,
    'escalationId': escalationId,
    'createdAt': createdAt,
    'resolvedAt': resolvedAt,
    'resolvedBy': resolvedBy,
  };
}
