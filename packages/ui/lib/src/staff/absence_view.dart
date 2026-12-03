import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../substitute/formatting.dart';
import '../substitute/substitute_widgets.dart';
import '../theme/innhopp_theme.dart';
import 'absence_cubit.dart';
import 'staff_home_cubit.dart' show AbsenceItem;
import 'staff_texts.dart';

/// The receipt, and later the page for one absence (step 10B,
/// Kvittering.html): the lessons with their status, which changes as
/// substitutes take them, and «Jeg er frisk likevel, trekk meldingen».
///
/// [firstDispatchAt] and [now] are set right after reporting, from the
/// answer to reportAbsence. Opened later from the list, they are null and
/// the screen shows only the status.
class AbsenceView extends StatelessWidget {
  const AbsenceView({
    super.key,
    required this.onDone,
    this.firstDispatchAt,
    this.now,
  });

  final VoidCallback onDone;
  final DateTime? firstDispatchAt;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          firstDispatchAt == null
              ? StaffTexts.absenceTitle
              : StaffTexts.receiptLabel,
        ),
        leading: IconButton(
          tooltip: StaffTexts.done,
          icon: const Icon(Icons.close),
          onPressed: onDone,
        ),
      ),
      body: SafeArea(
        child: BlocBuilder<AbsenceCubit, AbsenceState>(
          builder:
              (context, state) => switch (state) {
                AbsenceLoading() => const Center(
                  child: CircularProgressIndicator(),
                ),
                AbsenceNotFound() => Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    StaffTexts.notFound,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
                AbsenceReady() => _Ready(
                  state: state,
                  onDone: onDone,
                  firstDispatchAt: firstDispatchAt,
                  now: now,
                ),
              },
        ),
      ),
    );
  }
}

class _Ready extends StatelessWidget {
  const _Ready({
    required this.state,
    required this.onDone,
    required this.firstDispatchAt,
    required this.now,
  });

  final AbsenceReady state;
  final VoidCallback onDone;
  final DateTime? firstDispatchAt;
  final DateTime? now;

  Future<void> _confirmWithdraw(BuildContext context) async {
    final cubit = context.read<AbsenceCubit>();
    final yes = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text(StaffTexts.withdrawTitle),
            content: const Text(StaffTexts.withdrawBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text(StaffTexts.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text(StaffTexts.confirmWithdraw),
              ),
            ],
          ),
    );
    if (yes == true) await cubit.withdraw();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final item = state.item;
    final absence = item.absence.data;
    final first = firstDispatchAt;
    final String title;
    final String body;
    if (state.withdrawn) {
      title = StaffTexts.withdrawnTitle;
      body =
          state.substituteAlreadyHad
              ? StaffTexts.substituteAlreadyHas
              : StaffTexts.withdrawnBody;
    } else if (item.shifts.isEmpty) {
      title = StaffTexts.receiptTitle;
      body = StaffTexts.nothingToCover;
    } else {
      title = StaffTexts.receiptTitle;
      body =
          first == null
              ? StaffTexts.willNotify
              : StaffTexts.firstDispatch(first, now ?? DateTime.now());
    }
    final ended = !absence.endsAt.isAfter(now ?? DateTime.now());
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      children: [
        Text(
          periodText(absence.startsAt, absence.endsAt),
          style: text.labelLarge?.copyWith(color: InnhoppColors.primary),
        ),
        const SizedBox(height: 8),
        Text(title, style: text.displaySmall),
        const SizedBox(height: 8),
        Text(
          body,
          style: text.bodyLarge?.copyWith(color: InnhoppColors.inkSecondary),
        ),
        const SizedBox(height: 20),
        if (item.shifts.isNotEmpty) LessonStatusList(item: item),
        if (first != null && !state.withdrawn && item.shifts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Text(
              StaffTexts.willNotify,
              style: text.bodyMedium?.copyWith(color: InnhoppColors.inkMuted),
            ),
          ),
        if (state.withdrawFailed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              StaffTexts.withdrawFailed,
              style: text.bodyMedium?.copyWith(color: InnhoppColors.urgentText),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(onPressed: onDone, child: const Text(StaffTexts.done)),
        if (!state.withdrawn && !ended) ...[
          const SizedBox(height: 8),
          TextButton(
            key: const Key('withdraw'),
            onPressed:
                state.withdrawing ? null : () => _confirmWithdraw(context),
            child: const Text(StaffTexts.withdraw),
          ),
        ],
      ],
    );
  }
}

/// The lessons of an absence, one row each: time, what, and the status of
/// the shift it belongs to. Used on the receipt and in the list.
class LessonStatusList extends StatelessWidget {
  const LessonStatusList({super.key, required this.item});

  final AbsenceItem item;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final days = {for (final s in item.shifts) s.data.date}.length;
    return InfoCard(
      children: [
        for (final shift in item.shifts)
          for (final (i, lesson) in shift.data.lessons.indexed)
            Padding(
              key: Key('status-${shift.id}-$i'),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 110,
                    child: Text(
                      days > 1
                          ? '${weekdayShortText(shift.data.date)} '
                              '${clockText(lesson.startsAt)}'
                          : timeRangeText(lesson.startsAt, lesson.endsAt),
                      style: text.bodyMedium,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      StaffTexts.lessonText(lesson, shift.data.role),
                      style: text.bodyLarge,
                    ),
                  ),
                  _StatusChip(status: coverStatusOf(shift.data.status)),
                ],
              ),
            ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final CoverStatus status;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (status) {
      CoverStatus.covered => (
        InnhoppColors.primarySoft,
        InnhoppColors.primaryPressed,
      ),
      CoverStatus.waiting => (
        InnhoppColors.urgentSoft,
        InnhoppColors.urgentText,
      ),
      CoverStatus.withdrawn => (
        InnhoppColors.neutralSoft,
        InnhoppColors.neutralText,
      ),
    };
    return LabelChip(
      text: StaffTexts.coverLabel(status).toUpperCase(),
      background: background,
      foreground: foreground,
    );
  }
}
