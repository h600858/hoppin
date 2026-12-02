import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../theme/innhopp_theme.dart';
import 'formatting.dart';
import 'preferences_cubit.dart';
import 'substitute_texts.dart';
import 'substitute_widgets.dart';

/// «Når jeg vil jobbe» (step 9B2): days, earliest and latest, at most how
/// many days a week, the grades she likes, and how she wants to be asked.
/// Nothing is saved until she presses Lagre. Draws [PreferencesCubit], and
/// calls [onSaved] when the server has it.
class PreferencesView extends StatelessWidget {
  const PreferencesView({
    super.key,
    required this.onClose,
    required this.onSaved,
  });

  final VoidCallback onClose;
  final VoidCallback onSaved;

  static const _grades = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return BlocListener<PreferencesCubit, PreferencesState>(
      listenWhen: (before, now) => now.status == SaveStatus.saved,
      listener: (context, state) => onSaved(),
      child: Scaffold(
        appBar: AppBar(
          title: const Text(SubstituteTexts.preferencesTitle),
          leading: IconButton(
            tooltip: SubstituteTexts.close,
            icon: const Icon(Icons.close),
            onPressed: onClose,
          ),
        ),
        body: SafeArea(
          child: BlocBuilder<PreferencesCubit, PreferencesState>(
            builder: (context, state) {
              final cubit = context.read<PreferencesCubit>();
              final draft = state.draft;
              final saving = state.status == SaveStatus.saving;
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  InfoCard(
                    label: SubstituteTexts.weekdaysLabel,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (var day = 1; day <= 5; day++)
                            FilterChip(
                              key: Key('weekday-$day'),
                              label: Text(weekdayNumberShortText(day)),
                              selected: draft.weekdays.contains(day),
                              onSelected: (_) => cubit.toggleWeekday(day),
                            ),
                        ],
                      ),
                    ],
                  ),
                  InfoCard(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _TimeButton(
                              key: const Key('earliest'),
                              label: SubstituteTexts.earliestLabel,
                              time: draft.earliestStart,
                              onPicked: cubit.setEarliest,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _TimeButton(
                              key: const Key('latest'),
                              label: SubstituteTexts.latestLabel,
                              time: draft.latestEnd,
                              onPicked: cubit.setLatest,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  InfoCard(
                    label: SubstituteTexts.maxDaysLabel,
                    children: [
                      SegmentedButton<int>(
                        key: const Key('max-days'),
                        showSelectedIcon: false,
                        segments: [
                          for (var days = 1; days <= 5; days++)
                            ButtonSegment(value: days, label: Text('$days')),
                        ],
                        selected: {draft.maxDaysPerWeek},
                        onSelectionChanged:
                            (days) => cubit.setMaxDays(days.single),
                      ),
                    ],
                  ),
                  InfoCard(
                    label: SubstituteTexts.gradesLabel,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final grade in _grades)
                            FilterChip(
                              key: Key('grade-$grade'),
                              label: Text('$grade.'),
                              selected: draft.preferredGrades.contains(grade),
                              onSelected: (_) => cubit.toggleGrade(grade),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        SubstituteTexts.gradesHint,
                        style: text.bodySmall?.copyWith(
                          color: InnhoppColors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                  InfoCard(
                    label: SubstituteTexts.channelLabel,
                    children: [
                      SegmentedButton<NotificationChannel>(
                        key: const Key('channel'),
                        showSelectedIcon: false,
                        segments: [
                          for (final channel in NotificationChannel.values)
                            ButtonSegment(
                              value: channel,
                              label: Text(SubstituteTexts.channelText(channel)),
                            ),
                        ],
                        selected: {draft.notificationChannel},
                        onSelectionChanged:
                            (channels) => cubit.setChannel(channels.single),
                      ),
                    ],
                  ),
                  if (_message(state) case final message?)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        message,
                        style: text.bodyMedium?.copyWith(
                          color: InnhoppColors.urgentText,
                        ),
                      ),
                    ),
                  FilledButton(
                    onPressed: saving ? null : cubit.save,
                    child: Text(
                      saving ? SubstituteTexts.saving : SubstituteTexts.save,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  static String? _message(PreferencesState state) => switch (state.status) {
    SaveStatus.refused => SubstituteTexts.preferencesRefusal(state.refusal!),
    SaveStatus.failed => SubstituteTexts.saveFailed,
    _ => null,
  };
}

/// A time with its label. Opens Flutter's clock picker, in Norwegian and in
/// 24 hours from the app's locale.
class _TimeButton extends StatelessWidget {
  const _TimeButton({
    super.key,
    required this.label,
    required this.time,
    required this.onPicked,
  });

  final String label;
  final LocalTime time;
  final void Function(LocalTime time) onPicked;

  Future<void> _pick(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: time.hour, minute: time.minute),
      builder:
          (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          ),
    );
    if (picked != null) onPicked(LocalTime(picked.hour, picked.minute));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: text.labelMedium?.copyWith(color: InnhoppColors.inkMuted),
        ),
        const SizedBox(height: 6),
        OutlinedButton(
          onPressed: () => _pick(context),
          child: Text(localTimeText(time), style: text.titleMedium),
        ),
      ],
    );
  }
}
