import 'json/wire_enum.dart';

enum ShiftStatus implements WireEnum {
  pending('pending'),
  offering('offering'),
  claimed('claimed'),
  confirmed('confirmed'),
  completed('completed'),
  cancelled('cancelled'),
  escalated('escalated'),
  manuallyAssigned('manually_assigned'),
  unfilled('unfilled'),
  withdrawn('withdrawn');

  const ShiftStatus(this.value);

  /// The value stored in Firestore.
  @override
  final String value;

  static ShiftStatus fromValue(String value) => ShiftStatus.values.firstWhere(
    (status) => status.value == value,
    orElse: () => throw FormatException('Ukjent oppdragsstatus', value),
  );

  Set<ShiftStatus> get allowedNext => switch (this) {
    // manuallyAssigned: an admin can assign at any time, not only after
    // escalation (step 11B). Not from claimed: a substitute is taking it.
    ShiftStatus.pending => const {
      ShiftStatus.offering,
      ShiftStatus.withdrawn,
      ShiftStatus.manuallyAssigned,
    },
    ShiftStatus.offering => const {
      ShiftStatus.claimed,
      ShiftStatus.escalated,
      ShiftStatus.withdrawn,
      ShiftStatus.manuallyAssigned,
    },
    ShiftStatus.claimed => const {
      ShiftStatus.confirmed,
      ShiftStatus.offering,
      ShiftStatus.cancelled,
    },
    ShiftStatus.confirmed => const {ShiftStatus.completed},
    // offering: a new wave from the escalation. withdrawn: the absence was
    // withdrawn (step 8B).
    ShiftStatus.escalated => const {
      ShiftStatus.offering,
      ShiftStatus.manuallyAssigned,
      ShiftStatus.unfilled,
      ShiftStatus.withdrawn,
    },
    ShiftStatus.unfilled => const {ShiftStatus.manuallyAssigned},
    ShiftStatus.completed ||
    ShiftStatus.cancelled ||
    ShiftStatus.manuallyAssigned ||
    ShiftStatus.withdrawn => const {},
  };

  bool canTransitionTo(ShiftStatus next) => allowedNext.contains(next);
}
