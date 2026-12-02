import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../theme/innhopp_theme.dart';
import 'formatting.dart';
import 'preferences_cubit.dart' show SaveStatus;
import 'profile_cubit.dart';
import 'substitute_texts.dart';
import 'substitute_widgets.dart';
import 'unavailable_cubit.dart';

/// «Sett meg utilgjengelig» (step 9B2). Three quick choices, the period they
/// give, and what happened after saving. Below: her periods that are not
/// over, with Fjern on the ones she set herself.
///
/// Draws [UnavailableCubit], and [ProfileCubit] for the periods, which
/// follow Firestore: a new period shows up there when the server has it.
class UnavailableView extends StatelessWidget {
  const UnavailableView({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(SubstituteTexts.unavailableTitle),
        leading: IconButton(
          tooltip: SubstituteTexts.close,
          icon: const Icon(Icons.close),
          onPressed: onClose,
        ),
      ),
      body: SafeArea(
        child: BlocBuilder<UnavailableCubit, UnavailableState>(
          builder: (context, state) {
            final periods = context.watch<ProfileCubit>().state.periods;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (state.status == SaveStatus.saved)
                  _Saved(state: state, onClose: onClose)
                else
                  _Choose(state: state),
                _Periods(periods: periods, state: state),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Choose extends StatelessWidget {
  const _Choose({required this.state});

  final UnavailableState state;

  Future<void> _pickDays(BuildContext context) async {
    final cubit = context.read<UnavailableCubit>();
    final now = cubit.now();
    final today = DateTime(now.year, now.month, now.day);
    final first = state.first;
    final last = state.last;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: today,
      // As far as the server allows (MAX_UNAVAILABLE_DAYS).
      lastDate: today.add(const Duration(days: 92)),
      initialDateRange:
          first == null
              ? null
              : DateTimeRange(
                start: startOfLocalDay(first),
                end: startOfLocalDay(last ?? first),
              ),
    );
    if (picked == null) return;
    cubit.pickDays(
      LocalDate(picked.start.year, picked.start.month, picked.start.day),
      LocalDate(picked.end.year, picked.end.month, picked.end.day),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cubit = context.read<UnavailableCubit>();
    final saving = state.status == SaveStatus.saving;
    final period = cubit.period;
    final message = switch (state.status) {
      SaveStatus.refused => SubstituteTexts.unavailableRefusal(state.refusal!),
      SaveStatus.failed => SubstituteTexts.saveFailed,
      _ => null,
    };
    return InfoCard(
      children: [
        Text(SubstituteTexts.unavailableIntro, style: text.bodyLarge),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              key: const Key('choice-rest-of-today'),
              label: const Text(SubstituteTexts.restOfToday),
              selected: state.choice == UnavailableChoice.restOfToday,
              onSelected: (_) => cubit.choose(UnavailableChoice.restOfToday),
            ),
            ChoiceChip(
              key: const Key('choice-tomorrow'),
              label: const Text(SubstituteTexts.tomorrow),
              selected: state.choice == UnavailableChoice.tomorrow,
              onSelected: (_) => cubit.choose(UnavailableChoice.tomorrow),
            ),
            ChoiceChip(
              key: const Key('choice-days'),
              label: const Text(SubstituteTexts.chooseDays),
              selected: state.choice == UnavailableChoice.days,
              onSelected: (_) => _pickDays(context),
            ),
          ],
        ),
        if (state.complete) ...[
          const SizedBox(height: 12),
          Text(
            periodText(period.startsAt, period.endsAt),
            key: const Key('chosen-period'),
            style: text.titleMedium,
          ),
        ],
        if (message != null) ...[
          const SizedBox(height: 12),
          Text(
            message,
            style: text.bodyMedium?.copyWith(color: InnhoppColors.urgentText),
          ),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: saving || !state.complete ? null : cubit.save,
            style: FilledButton.styleFrom(
              backgroundColor: InnhoppColors.urgent,
            ),
            child: Text(
              saving ? SubstituteTexts.saving : SubstituteTexts.setUnavailable,
            ),
          ),
        ),
      ],
    );
  }
}

class _Saved extends StatelessWidget {
  const _Saved({required this.state, required this.onClose});

  final UnavailableState state;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InfoCard(
      children: [
        Text(SubstituteTexts.unavailableSaved, style: text.titleLarge),
        if (state.declined > 0) ...[
          const SizedBox(height: 8),
          Text(
            SubstituteTexts.declinedOffers(state.declined),
            style: text.bodyLarge,
          ),
        ],
        if (state.conflicts > 0) ...[
          const SizedBox(height: 8),
          Text(
            SubstituteTexts.conflicts(state.conflicts),
            style: text.bodyLarge?.copyWith(
              color: InnhoppColors.urgentText,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: onClose,
            child: const Text(SubstituteTexts.close),
          ),
        ),
      ],
    );
  }
}

class _Periods extends StatelessWidget {
  const _Periods({required this.periods, required this.state});

  final List<Doc<Availability>> periods;
  final UnavailableState state;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cubit = context.read<UnavailableCubit>();
    return InfoCard(
      label: SubstituteTexts.myPeriods,
      children: [
        if (periods.isEmpty)
          Text(SubstituteTexts.noPeriods, style: text.bodyMedium),
        for (final period in periods)
          Row(
            key: Key('period-${period.id}'),
            children: [
              Expanded(
                child: Text(
                  periodText(period.data.startsAt, period.data.endsAt),
                  style: text.bodyLarge,
                ),
              ),
              if (period.data.source == AvailabilitySource.admin)
                Text(
                  SubstituteTexts.setBySchool,
                  style: text.bodySmall?.copyWith(
                    color: InnhoppColors.inkMuted,
                  ),
                )
              else
                TextButton(
                  onPressed:
                      state.removing == null
                          ? () => cubit.remove(period.id)
                          : null,
                  child: const Text(SubstituteTexts.remove),
                ),
            ],
          ),
        if (state.removeFailed)
          Text(
            SubstituteTexts.removeFailed,
            style: text.bodyMedium?.copyWith(color: InnhoppColors.urgentText),
          ),
      ],
    );
  }
}
