import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../theme/innhopp_theme.dart';
import 'day_cubit.dart';
import 'formatting.dart';
import 'substitute_texts.dart';

/// "Dagen min" (sketch 01): the week strip, the rows for the chosen day, and
/// a dark line at the bottom while she has an open offer. Draws [DayCubit];
/// the shell around it has the bottom navigation.
class DayView extends StatelessWidget {
  const DayView({super.key, required this.onOpenOffer});

  /// Opens the offer screen.
  final void Function(String offerId) onOpenOffer;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DayCubit, DayState>(
      builder: (context, state) {
        final cubit = context.read<DayCubit>();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(state: state),
            WeekStrip(
              day: state.day,
              today: state.today,
              busyDays: state.overview.busyDays,
              onSelect: cubit.selectDay,
            ),
            Expanded(
              child: switch (state.status) {
                DayStatus.loading => const Center(
                  child: CircularProgressIndicator(),
                ),
                DayStatus.failed => _Failed(onRetry: cubit.retry),
                DayStatus.ready =>
                  state.overview.items.isEmpty
                      ? const _Empty()
                      : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        children: [
                          for (final item in state.overview.items)
                            DayItemCard(
                              key: Key('day-item-${item.shiftId}'),
                              item: item,
                              now: state.now,
                              onTap:
                                  item.offerId == null
                                      ? null
                                      : () => onOpenOffer(item.offerId!),
                            ),
                        ],
                      ),
              },
            ),
            if (state.status == DayStatus.ready &&
                state.overview.nextOpenOfferId != null)
              _OpenBanner(
                count: state.overview.openCount,
                left: state.overview.nextDeadline!.difference(state.now),
                onOpen: () => onOpenOffer(state.overview.nextOpenOfferId!),
              ),
          ],
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.state});

  final DayState state;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(SubstituteTexts.dayTitle, style: text.displaySmall),
          const SizedBox(height: 4),
          Text(
            dayHeadingText(state.day, state.today),
            style: text.bodyLarge?.copyWith(color: InnhoppColors.inkSecondary),
          ),
        ],
      ),
    );
  }
}

/// Monday to Friday of the chosen week, with arrows to the weeks around it
/// and a dot on days with an open offer or a shift of hers.
class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.day,
    required this.today,
    required this.busyDays,
    required this.onSelect,
  });

  final LocalDate day;
  final LocalDate today;
  final Set<LocalDate> busyDays;
  final void Function(LocalDate day) onSelect;

  @override
  Widget build(BuildContext context) {
    final monday = mondayOf(day);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Forrige uke',
            icon: const Icon(Icons.chevron_left),
            onPressed: () => onSelect(addDays(day, -7)),
          ),
          for (var i = 0; i < 5; i++)
            Expanded(
              child: _DayButton(
                key: Key('week-day-${addDays(monday, i)}'),
                date: addDays(monday, i),
                selected: addDays(monday, i) == day,
                isToday: addDays(monday, i) == today,
                busy: busyDays.contains(addDays(monday, i)),
                onTap: () => onSelect(addDays(monday, i)),
              ),
            ),
          IconButton(
            tooltip: 'Neste uke',
            icon: const Icon(Icons.chevron_right),
            onPressed: () => onSelect(addDays(day, 7)),
          ),
        ],
      ),
    );
  }
}

class _DayButton extends StatelessWidget {
  const _DayButton({
    super.key,
    required this.date,
    required this.selected,
    required this.isToday,
    required this.busy,
    required this.onTap,
  });

  final LocalDate date;
  final bool selected;
  final bool isToday;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final ink = selected ? Colors.white : InnhoppColors.ink;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: selected ? InnhoppColors.primary : InnhoppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color:
                isToday && !selected
                    ? InnhoppColors.primary
                    : InnhoppColors.border,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                Text(
                  weekdayShortText(date),
                  style: text.bodySmall?.copyWith(color: ink),
                ),
                Text(
                  '${date.day}',
                  style: text.titleMedium?.copyWith(color: ink),
                ),
                const SizedBox(height: 2),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color:
                        busy
                            ? (selected ? Colors.white : InnhoppColors.urgent)
                            : Colors.transparent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One row: time, what, where, and the label.
class DayItemCard extends StatelessWidget {
  const DayItemCard({
    super.key,
    required this.item,
    required this.now,
    required this.onTap,
  });

  final DayItem item;
  final DateTime now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final shift = item.shift;
    final where = [
      if (item.schoolName.isNotEmpty) item.schoolName,
      if (roomsText(shift) case final rooms?) rooms,
    ].join(' · ');
    final muted =
        item.kind != DayItemKind.open && item.kind != DayItemKind.mine;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: muted ? InnhoppColors.surfaceMuted : InnhoppColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color:
              item.kind == DayItemKind.open
                  ? InnhoppColors.urgentBorder
                  : InnhoppColors.border,
        ),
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
                  KindChip(kind: item.kind),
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
              if (item.deadline case final deadline?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    SubstituteTexts.answerWithin(deadline.difference(now)),
                    style: text.bodyMedium?.copyWith(
                      color: InnhoppColors.urgentText,
                      fontWeight: FontWeight.w600,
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

/// The label on a row.
class KindChip extends StatelessWidget {
  const KindChip({super.key, required this.kind});

  final DayItemKind kind;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (kind) {
      DayItemKind.open => (InnhoppColors.urgentSoft, InnhoppColors.urgentText),
      DayItemKind.mine => (
        InnhoppColors.primarySoft,
        InnhoppColors.primaryPressed,
      ),
      _ => (InnhoppColors.neutralSoft, InnhoppColors.neutralText),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        SubstituteTexts.kindLabel(kind),
        style: Theme.of(
          context,
        ).textTheme.labelMedium?.copyWith(color: foreground),
      ),
    );
  }
}

class _OpenBanner extends StatelessWidget {
  const _OpenBanner({
    required this.count,
    required this.left,
    required this.onOpen,
  });

  final int count;
  final Duration left;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      key: const Key('open-banner'),
      color: InnhoppColors.ink,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  SubstituteTexts.openBanner(count, left),
                  style: text.bodyMedium?.copyWith(color: Colors.white),
                ),
              ),
              TextButton(
                onPressed: onOpen,
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                child: const Text(SubstituteTexts.openBannerAction),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(SubstituteTexts.nothingThisDay, style: text.titleMedium),
          const SizedBox(height: 8),
          Text(
            SubstituteTexts.nothingHint,
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: InnhoppColors.inkMuted),
          ),
        ],
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(SubstituteTexts.loadFailed, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: onRetry,
            child: const Text(SubstituteTexts.retry),
          ),
        ],
      ),
    );
  }
}
