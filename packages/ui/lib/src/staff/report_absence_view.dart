import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../substitute/formatting.dart';
import '../substitute/substitute_widgets.dart';
import '../theme/innhopp_theme.dart';
import 'report_absence_cubit.dart';
import 'staff_texts.dart';

/// «Meld fravær» (step 10B, MeldFravaer.html): when, how long, her lessons
/// that day, and a note to the substitute. Never a reason (rule 11): the
/// field says so, and the server refuses a note that gives one.
///
/// Calls [onSent] with the receipt when the server has the absence.
class ReportAbsenceView extends StatefulWidget {
  const ReportAbsenceView({
    super.key,
    required this.onClose,
    required this.onSent,
  });

  final VoidCallback onClose;
  final void Function(AbsenceReceipt receipt) onSent;

  @override
  State<ReportAbsenceView> createState() => _ReportAbsenceViewState();
}

class _ReportAbsenceViewState extends State<ReportAbsenceView> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate(BuildContext context) async {
    final cubit = context.read<ReportAbsenceCubit>();
    final today = startOfLocalDay(cubit.today);
    final picked = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 92)),
      initialDate: startOfLocalDay(cubit.state.date),
    );
    if (picked == null) return;
    cubit.chooseDay(
      DayChoice.date,
      date: LocalDate(picked.year, picked.month, picked.day),
    );
  }

  Future<void> _pickLastDate(BuildContext context) async {
    final cubit = context.read<ReportAbsenceCubit>();
    final first = startOfLocalDay(cubit.state.date);
    final picked = await showDatePicker(
      context: context,
      firstDate: first,
      // At most 14 days, as the server allows.
      lastDate: first.add(const Duration(days: 13)),
      initialDate: first.add(const Duration(days: 1)),
    );
    if (picked == null) return;
    cubit.pickLastDate(LocalDate(picked.year, picked.month, picked.day));
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<ReportAbsenceCubit, ReportAbsenceState>(
      listenWhen:
          (before, now) =>
              before.status != ReportStatus.sent &&
              now.status == ReportStatus.sent,
      listener: (context, state) => widget.onSent(state.receipt!),
      child: Scaffold(
        appBar: AppBar(
          title: const Text(StaffTexts.report),
          leading: IconButton(
            tooltip: StaffTexts.cancel,
            icon: const Icon(Icons.close),
            onPressed: widget.onClose,
          ),
        ),
        body: SafeArea(
          child: BlocBuilder<ReportAbsenceCubit, ReportAbsenceState>(
            builder: (context, state) {
              if (state.status == ReportStatus.loading) {
                return const Center(child: CircularProgressIndicator());
              }
              return _form(context, state);
            },
          ),
        ),
      ),
    );
  }

  Widget _form(BuildContext context, ReportAbsenceState state) {
    final text = Theme.of(context).textTheme;
    final cubit = context.read<ReportAbsenceCubit>();
    final sending = state.status == ReportStatus.sending;
    final covered = state.covered.toSet();
    final message = switch (state.status) {
      ReportStatus.refused => StaffTexts.refusal(state.refusal!),
      ReportStatus.failed => StaffTexts.sendFailed,
      _ => null,
    };
    final lastDate = state.lastDate;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        InfoCard(
          label: StaffTexts.when,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  key: const Key('day-tomorrow'),
                  label: const Text(StaffTexts.tomorrow),
                  selected: state.dayChoice == DayChoice.tomorrow,
                  onSelected: (_) => cubit.chooseDay(DayChoice.tomorrow),
                ),
                ChoiceChip(
                  key: const Key('day-today'),
                  label: const Text(StaffTexts.today),
                  selected: state.dayChoice == DayChoice.today,
                  onSelected: (_) => cubit.chooseDay(DayChoice.today),
                ),
                ChoiceChip(
                  key: const Key('day-date'),
                  label: const Text(StaffTexts.pickDate),
                  selected: state.dayChoice == DayChoice.date,
                  onSelected: (_) => _pickDate(context),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              dayHeadingText(state.date, cubit.today),
              key: const Key('chosen-day'),
              style: text.titleMedium,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  key: const Key('span-whole'),
                  label: const Text(StaffTexts.wholeDay),
                  selected: state.span == SpanChoice.wholeDay,
                  onSelected: (_) => cubit.chooseSpan(SpanChoice.wholeDay),
                ),
                ChoiceChip(
                  key: const Key('span-part'),
                  label: const Text(StaffTexts.partOfDay),
                  selected: state.span == SpanChoice.partOfDay,
                  onSelected: (_) => cubit.chooseSpan(SpanChoice.partOfDay),
                ),
                ChoiceChip(
                  key: const Key('span-several'),
                  label: const Text(StaffTexts.severalDays),
                  selected: state.span == SpanChoice.severalDays,
                  onSelected: (_) => cubit.chooseSpan(SpanChoice.severalDays),
                ),
              ],
            ),
            if (state.span == SpanChoice.severalDays) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                key: const Key('last-day'),
                onPressed: () => _pickLastDate(context),
                child: Text(
                  lastDate == null
                      ? StaffTexts.pickLastDay
                      : StaffTexts.untilAndIncluding(longDateText(lastDate)),
                ),
              ),
            ],
          ],
        ),
        InfoCard(
          label: StaffTexts.yourLessons,
          children: [
            if (state.lessons.isEmpty)
              Text(StaffTexts.noLessons, style: text.bodyMedium)
            else ...[
              if (state.span == SpanChoice.partOfDay)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    StaffTexts.tapLessons,
                    style: text.bodySmall?.copyWith(
                      color: InnhoppColors.inkMuted,
                    ),
                  ),
                ),
              for (var i = 0; i < state.lessons.length; i++)
                _LessonRow(
                  key: Key('lesson-$i'),
                  entry: state.lessons[i],
                  covered: covered.contains(i),
                  onTap:
                      state.span == SpanChoice.partOfDay
                          ? () => cubit.toggleLesson(i)
                          : null,
                ),
            ],
          ],
        ),
        InfoCard(
          label: StaffTexts.noteLabel,
          children: [
            TextField(
              key: const Key('note'),
              controller: _note,
              maxLength: 300,
              maxLines: 3,
              minLines: 2,
              onChanged: cubit.setNote,
              decoration: const InputDecoration(hintText: StaffTexts.noteHint),
            ),
            Text(
              StaffTexts.noteWarning,
              style: text.bodySmall?.copyWith(
                color: InnhoppColors.urgentText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              message,
              style: text.bodyMedium?.copyWith(color: InnhoppColors.urgentText),
            ),
          ),
        FilledButton(
          key: const Key('send'),
          onPressed: sending || !state.complete ? null : cubit.send,
          child: Text(
            sending
                ? StaffTexts.sending
                : StaffTexts.reportButton(
                  lessons: covered.length,
                  days: state.days,
                ),
          ),
        ),
      ],
    );
  }
}

/// One lesson: time, what, and a mark when she is away from it.
class _LessonRow extends StatelessWidget {
  const _LessonRow({
    super.key,
    required this.entry,
    required this.covered,
    required this.onTap,
  });

  final TimetableEntry entry;
  final bool covered;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            SizedBox(
              width: 64,
              child: Text(
                localTimeText(entry.startTime),
                style: text.bodyMedium,
              ),
            ),
            Expanded(
              child: Text(StaffTexts.entryText(entry), style: text.bodyLarge),
            ),
            Icon(
              covered ? Icons.check_circle : Icons.radio_button_unchecked,
              color: covered ? InnhoppColors.primary : InnhoppColors.inkMuted,
            ),
          ],
        ),
      ),
    );
  }
}
