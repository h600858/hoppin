import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../theme/innhopp_theme.dart';
import 'day_cubit.dart';
import 'formatting.dart';
import 'profile_cubit.dart';
import 'substitute_texts.dart';
import 'substitute_widgets.dart';

/// "Mine oppdrag" (step 9B2, MineOppdrag.html): her shifts, coming and past,
/// one heading per day. At the bottom: how many this week against what she
/// said, and the way to set herself unavailable.
///
/// Draws [DayCubit], which builds the list from the same streams as "Dagen
/// min", and [ProfileCubit] for her preferences.
class MyShiftsView extends StatelessWidget {
  const MyShiftsView({
    super.key,
    required this.onOpenOffer,
    required this.onSetUnavailable,
  });

  /// Opens the shift, on the offer screen.
  final void Function(String offerId) onOpenOffer;
  final VoidCallback onSetUnavailable;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return DefaultTabController(
      length: 2,
      child: BlocBuilder<DayCubit, DayState>(
        builder: (context, state) {
          final mine = state.myShifts;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Text(
                  SubstituteTexts.myShiftsTitle,
                  style: text.displaySmall,
                ),
              ),
              const TabBar(
                tabs: [
                  Tab(text: SubstituteTexts.tabUpcoming),
                  Tab(text: SubstituteTexts.tabPast),
                ],
              ),
              Expanded(
                child: switch (state.status) {
                  DayStatus.loading => const Center(
                    child: CircularProgressIndicator(),
                  ),
                  DayStatus.failed => FailedMessage(
                    text: SubstituteTexts.loadFailed,
                    retryText: SubstituteTexts.retry,
                    onRetry: context.read<DayCubit>().retry,
                  ),
                  DayStatus.ready => TabBarView(
                    children: [
                      _ShiftList(
                        key: const Key('my-shifts-upcoming'),
                        items: mine.upcoming,
                        today: state.today,
                        empty: SubstituteTexts.noUpcoming,
                        emptyHint: SubstituteTexts.noUpcomingHint,
                        onOpenOffer: onOpenOffer,
                      ),
                      _ShiftList(
                        key: const Key('my-shifts-past'),
                        items: mine.past,
                        today: state.today,
                        empty: SubstituteTexts.noPast,
                        emptyHint: null,
                        onOpenOffer: onOpenOffer,
                      ),
                    ],
                  ),
                },
              ),
              _WeekFooter(
                thisWeek: mine.thisWeek,
                onSetUnavailable: onSetUnavailable,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// "I morgen · onsdag 24. september", or "Mandag 23. november".
String _dayGroupText(LocalDate date, LocalDate today) {
  final heading = dayHeadingText(date, today);
  return date == today || date == addDays(today, 1)
      ? '$heading · ${longDateText(date)}'
      : heading;
}

class _ShiftList extends StatelessWidget {
  const _ShiftList({
    super.key,
    required this.items,
    required this.today,
    required this.empty,
    required this.emptyHint,
    required this.onOpenOffer,
  });

  final List<MyShiftItem> items;
  final LocalDate today;
  final String empty;
  final String? emptyHint;
  final void Function(String offerId) onOpenOffer;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(empty, style: text.titleMedium),
            if (emptyHint case final hint?) ...[
              const SizedBox(height: 8),
              Text(
                hint,
                textAlign: TextAlign.center,
                style: text.bodyMedium?.copyWith(color: InnhoppColors.inkMuted),
              ),
            ],
          ],
        ),
      );
    }
    final children = <Widget>[];
    LocalDate? day;
    for (final item in items) {
      if (item.shift.date != day) {
        day = item.shift.date;
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
            child: Text(
              _dayGroupText(item.shift.date, today),
              style: text.titleSmall?.copyWith(color: InnhoppColors.inkMuted),
            ),
          ),
        );
      }
      children.add(
        MyShiftCard(
          key: Key('my-shift-${item.shiftId}'),
          item: item,
          onTap: item.offerId == null ? null : () => onOpenOffer(item.offerId!),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: children,
    );
  }
}

/// One shift of hers: time, what, where, and the label.
class MyShiftCard extends StatelessWidget {
  const MyShiftCard({super.key, required this.item, required this.onTap});

  final MyShiftItem item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final shift = item.shift;
    final where = [
      if (item.schoolName.isNotEmpty) item.schoolName,
      if (roomsText(shift) case final rooms?) rooms,
    ].join(' · ');
    final (background, foreground) = switch (item.status) {
      MyShiftStatus.waiting => (
        InnhoppColors.urgentSoft,
        InnhoppColors.urgentText,
      ),
      MyShiftStatus.confirmed => (
        InnhoppColors.primarySoft,
        InnhoppColors.primaryPressed,
      ),
      MyShiftStatus.done => (
        InnhoppColors.neutralSoft,
        InnhoppColors.neutralText,
      ),
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color:
          item.status == MyShiftStatus.done
              ? InnhoppColors.surfaceMuted
              : InnhoppColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: InnhoppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      timeRangeText(shift.startsAt, shift.endsAt),
                      style: text.titleMedium,
                    ),
                  ),
                  LabelChip(
                    text: SubstituteTexts.statusLabel(item.status),
                    background: background,
                    foreground: foreground,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(shiftTitleText(shift), style: text.bodyLarge),
              if (where.isNotEmpty)
                Text(
                  where,
                  style: text.bodyMedium?.copyWith(
                    color: InnhoppColors.inkMuted,
                  ),
                ),
              // The note from the teacher, in the app only (step 10B).
              if (shift.substituteNote case final note?)
                if (item.status != MyShiftStatus.done)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      note,
                      style: text.bodyMedium?.copyWith(
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WeekFooter extends StatelessWidget {
  const _WeekFooter({required this.thisWeek, required this.onSetUnavailable});

  final int thisWeek;
  final VoidCallback onSetUnavailable;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final maxDays = context.select<ProfileCubit, int?>(
      (cubit) => cubit.state.profile?.preferences.maxDaysPerWeek,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      decoration: const BoxDecoration(
        color: InnhoppColors.surface,
        border: Border(top: BorderSide(color: InnhoppColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(SubstituteTexts.thisWeek(thisWeek), style: text.titleMedium),
          if (maxDays != null)
            Text(
              SubstituteTexts.maxDays(maxDays),
              style: text.bodyMedium?.copyWith(color: InnhoppColors.inkMuted),
            ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: onSetUnavailable,
            style: OutlinedButton.styleFrom(
              foregroundColor: InnhoppColors.urgentText,
              side: const BorderSide(color: InnhoppColors.urgentBorder),
            ),
            child: const Text(SubstituteTexts.setUnavailable),
          ),
        ],
      ),
    );
  }
}
