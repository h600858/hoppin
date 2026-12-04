import '../json/wire_enum.dart';
import '../models/school_config.dart';
import '../staff/staff_actions.dart';

/// What admin web asks the server to do (step 11B, callables.json). Throws
/// ActionFailure when the call itself fails, as SubstituteActions. A refusal
/// is an answer, not an error.
abstract interface class AdminActions {
  /// assignManually. Null when she got it, else why not.
  Future<ManualAssignmentRefusal?> assignManually({
    required String shiftId,
    required String substituteId,
  });

  /// sendNewWave. False when the shift was no longer escalated.
  Future<bool> sendNewWave(String shiftId);

  /// resolveEscalation. False when the shift was no longer escalated.
  Future<bool> resolveEscalation(String shiftId, InternalSolution solution);

  /// updateSchoolConfig. Null when saved, else why not.
  Future<ConfigRefusal?> updateSchoolConfig(ConfigChangeRequest request);

  /// createAbsence: «Nytt behov».
  Future<AbsenceReceipt> createAbsence(AdminAbsenceRequest request);

  /// closeAdminTask. False when it was already closed, or is an escalation.
  Future<bool> closeAdminTask(String taskId);
}

/// ManualAssignmentRefusal in callables.json.
enum ManualAssignmentRefusal implements WireEnum {
  /// Covered, withdrawn or cancelled.
  notOpen('not_open'),

  /// A substitute is taking it right now, in the undo window.
  claimed('claimed'),
  ended('ended'),
  notInPool('not_in_pool'),
  policeCertificate('police_certificate'),
  inactive('inactive'),
  role('role'),
  timeCollision('time_collision'),
  classBlock('class_block'),
  workingTimeLimit('working_time_limit'),
  formalCompetence('formal_competence');

  const ManualAssignmentRefusal(this.value);

  @override
  final String value;
}

/// How an escalation was solved inside the school (ResolveEscalationRequest).
enum InternalSolution implements WireEnum {
  internalStaff('internal_staff'),
  mergedGroups('merged_groups'),
  otherInternal('other_internal');

  const InternalSolution(this.value);

  @override
  final String value;
}

/// ConfigRefusal in callables.json.
enum ConfigRefusal implements WireEnum {
  reasonMissing('reason_missing'),
  noChange('no_change'),

  /// Someone else saved first. Read again.
  staleVersion('stale_version');

  const ConfigRefusal(this.value);

  @override
  final String value;
}

/// The six switches an admin may turn (ConfigSwitches in callables.json).
/// Never the police certificate (rule 10).
class ConfigSwitches {
  const ConfigSwitches({
    required this.dispatchEnabled,
    required this.roleMatch,
    required this.timeCollision,
    required this.classBlocks,
    required this.workingTimeLimits,
    required this.alreadyAsked,
  });

  /// As they are in [config].
  factory ConfigSwitches.of(SchoolConfig config) => ConfigSwitches(
    dispatchEnabled: config.dispatchEnabled,
    roleMatch: config.filters.roleMatch,
    timeCollision: config.filters.timeCollision,
    classBlocks: config.filters.classBlocks,
    workingTimeLimits: config.filters.workingTimeLimits,
    alreadyAsked: config.filters.alreadyAsked,
  );

  final bool dispatchEnabled;
  final bool roleMatch;
  final bool timeCollision;
  final bool classBlocks;
  final bool workingTimeLimits;
  final bool alreadyAsked;

  ConfigSwitches copyWith({
    bool? dispatchEnabled,
    bool? roleMatch,
    bool? timeCollision,
    bool? classBlocks,
    bool? workingTimeLimits,
    bool? alreadyAsked,
  }) => ConfigSwitches(
    dispatchEnabled: dispatchEnabled ?? this.dispatchEnabled,
    roleMatch: roleMatch ?? this.roleMatch,
    timeCollision: timeCollision ?? this.timeCollision,
    classBlocks: classBlocks ?? this.classBlocks,
    workingTimeLimits: workingTimeLimits ?? this.workingTimeLimits,
    alreadyAsked: alreadyAsked ?? this.alreadyAsked,
  );

  Map<String, Object?> toMap() => {
    'dispatchEnabled': dispatchEnabled,
    'roleMatch': roleMatch,
    'timeCollision': timeCollision,
    'classBlocks': classBlocks,
    'workingTimeLimits': workingTimeLimits,
    'alreadyAsked': alreadyAsked,
  };
}

/// UpdateSchoolConfigRequest.
class ConfigChangeRequest {
  const ConfigChangeRequest({
    required this.schoolId,
    required this.expectedVersion,
    required this.settings,
    required this.reason,
  });

  final String schoolId;

  /// The version the admin looked at.
  final int expectedVersion;
  final ConfigSwitches settings;
  final String reason;

  Map<String, Object?> toMap() => {
    'schoolId': schoolId,
    'expectedVersion': expectedVersion,
    'settings': settings.toMap(),
    'reason': reason,
  };
}

/// CreateAbsenceRequest: the same as the app's, plus who is away and a
/// comment for the school only (rule 11).
class AdminAbsenceRequest {
  const AdminAbsenceRequest({
    required this.staffId,
    required this.absence,
    required this.comment,
  });

  final String staffId;
  final AbsenceRequest absence;
  final String? comment;

  Map<String, Object?> toMap() => {
    'staffId': staffId,
    ...absence.toMap(),
    'comment': comment,
  };
}
