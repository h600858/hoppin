import 'package:domain/domain.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum AssignStatus { choosing, sending, refused, failed, assigned }

class AssignState {
  const AssignState({
    required this.status,
    this.query = '',
    this.refusal,
    this.assignedName,
  });

  final AssignStatus status;
  final String query;
  final ManualAssignmentRefusal? refusal;
  final String? assignedName;

  AssignState copyWith({
    AssignStatus? status,
    String? query,
    ManualAssignmentRefusal? refusal,
    String? assignedName,
  }) => AssignState(
    status: status ?? this.status,
    query: query ?? this.query,
    refusal: refusal,
    assignedName: assignedName ?? this.assignedName,
  );
}

/// «Tildel manuelt» from the table (step 11B, decisions/0021, 1a and 2a):
/// search the school's substitutes by name and give her the shift. The
/// server checks the hard filters and says which one stopped it.
class AssignCubit extends Cubit<AssignState> {
  AssignCubit({
    required AdminActions actions,
    required this.shiftId,
    required List<Doc<Substitute>> substitutes,
  }) : _actions = actions,
       _substitutes = substitutes,
       super(const AssignState(status: AssignStatus.choosing));

  final AdminActions _actions;
  final String shiftId;
  final List<Doc<Substitute>> _substitutes;

  /// The substitutes whose name has every word of the search, in order of
  /// name.
  List<Doc<Substitute>> get matches {
    final words =
        state.query
            .toLowerCase()
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .toList();
    return [
      for (final s in _substitutes)
        if (words.every((w) => s.data.name.toLowerCase().contains(w))) s,
    ];
  }

  void search(String query) =>
      emit(state.copyWith(status: AssignStatus.choosing, query: query));

  Future<void> assign(Doc<Substitute> substitute) async {
    if (state.status == AssignStatus.sending ||
        state.status == AssignStatus.assigned) {
      return;
    }
    emit(state.copyWith(status: AssignStatus.sending));
    try {
      final refusal = await _actions.assignManually(
        shiftId: shiftId,
        substituteId: substitute.id,
      );
      emit(
        refusal == null
            ? state.copyWith(
              status: AssignStatus.assigned,
              assignedName: substitute.data.name,
            )
            : state.copyWith(status: AssignStatus.refused, refusal: refusal),
      );
    } on ActionFailure {
      emit(state.copyWith(status: AssignStatus.failed));
    }
  }
}
