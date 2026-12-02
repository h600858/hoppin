import '../enums.dart';
import '../json/common_fields.dart';
import '../json/field_reader.dart';

/// A shift handed to a person after the deadline: the decision package
/// (plan 7.7). Collection: escalations. Document ID is the last wave's
/// decisionId.
class Escalation {
  const Escalation({
    required this.tenantId,
    required this.schoolId,
    required this.shiftId,
    required this.decisionId,
    required this.notifiedStaffIds,
    required this.asked,
    required this.suggestions,
    required this.alternatives,
    required this.createdAt,
    required this.resolvedAt,
    required this.resolvedBy,
    required this.resolution,
  });

  factory Escalation.fromMap(Map<Object?, Object?> map) => readObject(
    map,
    'Escalation',
    (r) => Escalation(
      tenantId: r.documentId('tenantId'),
      schoolId: r.documentId('schoolId'),
      shiftId: r.documentId('shiftId'),
      decisionId: r.documentId('decisionId'),
      notifiedStaffIds: r.list(
        'notifiedStaffIds',
        readDocumentId,
        unique: true,
      ),
      asked: r.list(
        'asked',
        (value, label) => readObject(value, label, EscalationAsked._read),
      ),
      suggestions: r.list(
        'suggestions',
        (value, label) => readObject(value, label, EscalationSuggestion._read),
        maxItems: 5,
      ),
      alternatives: r.list(
        'alternatives',
        (value, label) => readObject(value, label, InternalAlternative._read),
        maxItems: 5,
      ),
      createdAt: r.instant('createdAt'),
      resolvedAt: r.instantOrNull('resolvedAt'),
      resolvedBy: r.documentIdOrNull('resolvedBy'),
      resolution: r.enumOrNull('resolution', EscalationResolution.values),
    ),
  );

  final String tenantId;
  final String schoolId;
  final String shiftId;
  final String decisionId;
  final List<String> notifiedStaffIds;

  /// Everyone who got the offer, in the order it went out, and the answer.
  final List<EscalationAsked> asked;

  /// The best remaining candidates, ranked, with a short reason each.
  final List<EscalationSuggestion> suggestions;

  /// Staff at the school who teach nothing in some or all of the lessons.
  final List<InternalAlternative> alternatives;
  final DateTime createdAt;
  final DateTime? resolvedAt;
  final String? resolvedBy;

  /// How it was solved. Null while open.
  final EscalationResolution? resolution;

  bool get isOpen => resolvedAt == null;

  Map<String, Object?> toMap() => {
    'tenantId': tenantId,
    'schoolId': schoolId,
    'shiftId': shiftId,
    'decisionId': decisionId,
    'notifiedStaffIds': notifiedStaffIds,
    'asked': [for (final entry in asked) entry.toMap()],
    'suggestions': [for (final suggestion in suggestions) suggestion.toMap()],
    'alternatives': [
      for (final alternative in alternatives) alternative.toMap(),
    ],
    'createdAt': createdAt,
    'resolvedAt': resolvedAt,
    'resolvedBy': resolvedBy,
    'resolution': resolution?.value,
  };
}

class EscalationSuggestion {
  const EscalationSuggestion({
    required this.substituteId,
    required this.rank,
    required this.score,
    required this.reason,
  });

  static EscalationSuggestion _read(FieldReader r) => EscalationSuggestion(
    substituteId: r.documentId('substituteId'),
    rank: r.integer('rank', min: 1),
    score: r.number('score', min: 0, max: 100),
    reason: r.string('reason', maxLength: 200),
  );

  final String substituteId;
  final int rank;
  final double score;
  final String reason;

  Map<String, Object?> toMap() => {
    'substituteId': substituteId,
    'rank': rank,
    'score': score,
    'reason': reason,
  };
}

class EscalationAsked {
  const EscalationAsked({
    required this.substituteId,
    required this.wave,
    required this.sentAt,
    required this.answer,
    required this.respondedAt,
  });

  static EscalationAsked _read(FieldReader r) => EscalationAsked(
    substituteId: r.documentId('substituteId'),
    wave: r.integer('wave', min: 1),
    sentAt: r.instant('sentAt'),
    answer: r.enumValue('answer', EscalationAnswer.values),
    respondedAt: r.instantOrNull('respondedAt'),
  );

  final String substituteId;
  final int wave;
  final DateTime sentAt;
  final EscalationAnswer answer;
  final DateTime? respondedAt;

  Map<String, Object?> toMap() => {
    'substituteId': substituteId,
    'wave': wave,
    'sentAt': sentAt,
    'answer': answer.value,
    'respondedAt': respondedAt,
  };
}

class InternalAlternative {
  const InternalAlternative({
    required this.staffId,
    required this.freeLessons,
    required this.allLessons,
  });

  static InternalAlternative _read(FieldReader r) => InternalAlternative(
    staffId: r.documentId('staffId'),
    freeLessons: r.integer('freeLessons', min: 1),
    allLessons: r.boolean('allLessons'),
  );

  final String staffId;

  /// How many of the shift's lessons the person is free for.
  final int freeLessons;
  final bool allLessons;

  Map<String, Object?> toMap() => {
    'staffId': staffId,
    'freeLessons': freeLessons,
    'allLessons': allLessons,
  };
}
