import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../substitute/formatting.dart';
import '../theme/innhopp_theme.dart';
import 'admin_texts.dart';
import 'admin_widgets.dart';
import 'escalation_cubit.dart';
import 'overview_cubit.dart';

/// The open escalations (step 11B), from the overview's state. Usually none
/// or one or two.
class EscalationsView extends StatelessWidget {
  const EscalationsView({super.key, required this.onOpen});

  final void Function(String escalationId) onOpen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return BlocBuilder<OverviewCubit, OverviewState>(
      builder: (context, state) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(36, 28, 36, 28),
          children: [
            Text(AdminTexts.escalationsTitle, style: text.displaySmall),
            const SizedBox(height: 22),
            if (state.escalations.isEmpty)
              Text(
                AdminTexts.noEscalations,
                style: text.bodyLarge?.copyWith(color: InnhoppColors.inkMuted),
              ),
            for (final item in state.escalations)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: AdminCard(
                  child: ListTile(
                    key: Key('escalation-${item.escalation.id}'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    leading: const Icon(
                      Icons.warning_amber_rounded,
                      color: InnhoppColors.urgent,
                    ),
                    title: Text(
                      item.shift == null ? '' : shiftTitleText(item.shift!),
                      style: text.titleMedium,
                    ),
                    subtitle:
                        item.shift == null
                            ? null
                            : Text(
                              '${_capitalise(longDateText(item.shift!.date))}, '
                              '${timeRangeText(item.shift!.startsAt, item.shift!.endsAt)}',
                            ),
                    trailing: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: InnhoppColors.urgent,
                      ),
                      onPressed: () => onOpen(item.escalation.id),
                      child: const Text(AdminTexts.solveNow),
                    ),
                    onTap: () => onOpen(item.escalation.id),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// One escalation (step 11B, AdminEskalering.html): the shift in plain
/// words, the five best candidates with one sentence each, staff who are
/// free, who was asked, and the three ways to solve it.
class EscalationView extends StatelessWidget {
  const EscalationView({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return BlocBuilder<EscalationCubit, EscalationState>(
      builder: (context, state) {
        final back = Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text(AdminTexts.backToday),
          ),
        );
        return switch (state) {
          EscalationLoading() => const Center(
            child: CircularProgressIndicator(),
          ),
          EscalationNotFound() => ListView(
            padding: const EdgeInsets.fromLTRB(36, 28, 36, 28),
            children: [
              back,
              const SizedBox(height: 16),
              Text(AdminTexts.notFound, style: text.bodyLarge),
            ],
          ),
          EscalationReady() => _Ready(state: state, back: back),
        };
      },
    );
  }
}

class _Ready extends StatelessWidget {
  const _Ready({required this.state, required this.back});

  final EscalationReady state;
  final Widget back;

  Future<void> _assign(
    BuildContext context,
    EscalationSuggestion suggestion,
    String name,
  ) async {
    final cubit = context.read<EscalationCubit>();
    final yes = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(AdminTexts.confirmAssign(name)),
            content: const Text(AdminTexts.confirmAssignBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text(AdminTexts.cancel),
              ),
              FilledButton(
                key: const Key('confirm-assign'),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text(AdminTexts.assignButton),
              ),
            ],
          ),
    );
    if (yes == true) await cubit.assign(suggestion.substituteId);
  }

  Future<void> _resolve(BuildContext context) async {
    final cubit = context.read<EscalationCubit>();
    final solution = await showDialog<InternalSolution>(
      context: context,
      builder:
          (context) => SimpleDialog(
            title: const Text(AdminTexts.solveTitle),
            children: [
              for (final s in InternalSolution.values)
                SimpleDialogOption(
                  key: Key('solution-${s.name}'),
                  onPressed: () => Navigator.of(context).pop(s),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(AdminTexts.solution(s)),
                  ),
                ),
            ],
          ),
    );
    if (solution != null) await cubit.resolve(solution);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cubit = context.read<EscalationCubit>();
    final escalation = state.escalation.data;
    final shift = state.shift;
    final deadline = shift?.deadlineAt ?? escalation.createdAt;
    final resolution = escalation.resolution;
    final notice = switch (state.notice) {
      AssignmentRefused(:final refusal) => AdminTexts.assignmentRefusal(
        refusal,
      ),
      NoLongerEscalated() => AdminTexts.notEscalatedAnymore,
      EscalationActionFailed() => AdminTexts.actionFailed,
      null => null,
    };
    String substituteName(String id) =>
        state.substituteNames[id] ?? AdminTexts.unknownPerson;
    final waves = <int, List<EscalationAsked>>{};
    for (final entry in escalation.asked) {
      waves.putIfAbsent(entry.wave, () => []).add(entry);
    }
    final canAct = !state.resolved && !state.busy;

    final header = AdminCard(
      padding: const EdgeInsets.all(24),
      child: Wrap(
        spacing: 24,
        runSpacing: 16,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CapsLabel(
                  state.resolved
                      ? AdminTexts.resolved
                      : AdminTexts.escalatedToYou,
                  color:
                      state.resolved
                          ? InnhoppColors.primary
                          : InnhoppColors.urgentText,
                ),
                const SizedBox(height: 4),
                if (!state.resolved)
                  Text(
                    AdminTexts.deadlinePassed(deadline, state.now),
                    style: text.bodyMedium?.copyWith(
                      color: InnhoppColors.urgentText,
                    ),
                  ),
                if (resolution != null)
                  Text(
                    AdminTexts.resolution(resolution),
                    style: text.bodyMedium?.copyWith(
                      color: InnhoppColors.primary,
                    ),
                  ),
                const SizedBox(height: 8),
                if (shift != null) ...[
                  Text(shiftTitleText(shift), style: text.displaySmall),
                  const SizedBox(height: 4),
                  Text(
                    AdminTexts.shiftWhen(shift, jobRoleText(shift.role)),
                    style: text.bodyLarge?.copyWith(
                      color: InnhoppColors.inkSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              OutlinedButton(
                key: const Key('resolve'),
                onPressed: canAct ? () => _resolve(context) : null,
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                child: const Text(AdminTexts.resolvedInternally),
              ),
              FilledButton(
                key: const Key('new-wave'),
                onPressed: canAct ? cubit.sendNewWave : null,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                child: const Text(AdminTexts.newWave),
              ),
            ],
          ),
        ],
      ),
    );

    final candidates = AdminCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(AdminTexts.candidates, style: text.titleLarge),
          const SizedBox(height: 4),
          Text(
            AdminTexts.candidatesHint,
            style: text.bodyMedium?.copyWith(color: InnhoppColors.inkMuted),
          ),
          const SizedBox(height: 12),
          if (escalation.suggestions.isEmpty)
            Text(AdminTexts.noCandidates, style: text.bodyLarge),
          for (final suggestion in escalation.suggestions)
            Padding(
              key: Key('suggestion-${suggestion.substituteId}'),
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(
                      '${suggestion.rank}',
                      style: text.titleMedium?.copyWith(
                        color: InnhoppColors.inkMuted,
                      ),
                    ),
                  ),
                  CircleAvatar(
                    backgroundColor: InnhoppColors.primarySoft,
                    child: Text(
                      initialsOf(substituteName(suggestion.substituteId)),
                      style: text.labelLarge?.copyWith(
                        color: InnhoppColors.primaryPressed,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          substituteName(suggestion.substituteId),
                          style: text.titleMedium,
                        ),
                        Text(
                          suggestion.reason,
                          style: text.bodyMedium?.copyWith(
                            color: InnhoppColors.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    suggestion.score.round().toString(),
                    style: text.titleLarge?.copyWith(
                      color: InnhoppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 16),
                  FilledButton(
                    key: Key('assign-${suggestion.substituteId}'),
                    onPressed:
                        canAct
                            ? () => _assign(
                              context,
                              suggestion,
                              substituteName(suggestion.substituteId),
                            )
                            : null,
                    child: const Text(AdminTexts.assignButton),
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    final alternatives = AdminCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(AdminTexts.alternatives, style: text.titleLarge),
          const SizedBox(height: 8),
          for (final alternative in escalation.alternatives)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CapsLabel(AdminTexts.internalFree),
                  Text(
                    AdminTexts.alternative(
                      state.staffNames[alternative.staffId] ??
                          AdminTexts.unknownPerson,
                      alternative,
                    ),
                    style: text.bodyLarge,
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    final askedCard = AdminCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(AdminTexts.asked, style: text.titleLarge),
          Text(
            AdminTexts.askedSummary(waves.length, escalation.asked.length),
            style: text.bodyMedium?.copyWith(color: InnhoppColors.inkMuted),
          ),
          for (final entry in waves.entries) ...[
            const SizedBox(height: 14),
            CapsLabel(
              AdminTexts.waveHeading(entry.key, entry.value.first.sentAt),
            ),
            for (final a in entry.value)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        substituteName(a.substituteId),
                        style: text.bodyLarge,
                      ),
                    ),
                    Text(
                      clockText(a.sentAt),
                      style: text.bodySmall?.copyWith(
                        color: InnhoppColors.inkMuted,
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 96,
                      child: Text(
                        AdminTexts.answer(a.answer).toUpperCase(),
                        textAlign: TextAlign.right,
                        style: text.labelMedium?.copyWith(
                          color:
                              a.answer == EscalationAnswer.noAnswer
                                  ? InnhoppColors.inkMuted
                                  : InnhoppColors.urgentText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1100;
        final left = [
          candidates,
          if (escalation.alternatives.isNotEmpty) ...[
            const SizedBox(height: 20),
            alternatives,
          ],
        ];
        return ListView(
          padding:
              constraints.maxWidth >= 700
                  ? const EdgeInsets.fromLTRB(36, 20, 36, 28)
                  : const EdgeInsets.all(16),
          children: [
            back,
            const SizedBox(height: 12),
            header,
            if (notice != null) ...[
              const SizedBox(height: 12),
              Text(
                notice,
                key: const Key('escalation-notice'),
                style: text.bodyLarge?.copyWith(
                  color: InnhoppColors.urgentText,
                ),
              ),
            ],
            if (state.busy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            const SizedBox(height: 20),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: Column(children: left)),
                  const SizedBox(width: 20),
                  Expanded(flex: 2, child: askedCard),
                ],
              )
            else ...[
              ...left,
              const SizedBox(height: 20),
              askedCard,
            ],
          ],
        );
      },
    );
  }
}

String _capitalise(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
