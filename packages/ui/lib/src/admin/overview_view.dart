import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../substitute/formatting.dart';
import '../substitute/substitute_widgets.dart';
import '../theme/innhopp_theme.dart';
import 'admin_dialogs.dart';
import 'admin_texts.dart';
import 'admin_widgets.dart';
import 'overview_cubit.dart';

/// Dagens oversikt (step 11B, AdminOversikt.html): the four numbers, the
/// shifts of the day, what happens, and the inbox. Live.
class OverviewView extends StatelessWidget {
  const OverviewView({
    super.key,
    required this.actions,
    required this.onOpenEscalation,
    this.clock,
    this.newKey,
  });

  /// For the dialogs: assign, new need.
  final AdminActions actions;
  final void Function(String escalationId) onOpenEscalation;
  final DateTime Function()? clock;
  final String Function()? newKey;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OverviewCubit, OverviewState>(
      builder: (context, state) {
        if (state.status == OverviewStatus.failed) {
          return FailedMessage(
            text: AdminTexts.loadFailed,
            retryText: AdminTexts.retry,
            onRetry: context.read<OverviewCubit>().retry,
          );
        }
        return LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 1100;
            final padding =
                constraints.maxWidth >= 700
                    ? const EdgeInsets.fromLTRB(36, 28, 36, 28)
                    : const EdgeInsets.all(16);
            final table = _ShiftTable(
              state: state,
              wide: constraints.maxWidth >= 760,
              onOpenEscalation: onOpenEscalation,
              onAssign: (row) => _assign(context, state, row),
            );
            final side = [
              _Activity(state: state),
              if (state.tasks.isNotEmpty) ...[
                const SizedBox(height: 20),
                _Inbox(state: state),
              ],
            ];
            return ListView(
              padding: padding,
              children: [
                _Header(
                  state: state,
                  onNewNeed: () => _newNeed(context, state),
                  onDispatch: () => _dispatch(context, state),
                ),
                if (!state.dispatchEnabled) ...[
                  const SizedBox(height: 16),
                  const _PausedBanner(),
                ],
                const SizedBox(height: 22),
                _Counts(
                  state: state,
                  onOpenEscalation: onOpenEscalation,
                  columns: constraints.maxWidth >= 700 ? 4 : 2,
                ),
                const SizedBox(height: 22),
                if (state.status == OverviewStatus.loading)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: table),
                      const SizedBox(width: 20),
                      SizedBox(width: 340, child: Column(children: side)),
                    ],
                  )
                else ...[
                  table,
                  const SizedBox(height: 20),
                  ...side,
                ],
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _assign(
    BuildContext context,
    OverviewState state,
    ShiftRow row,
  ) => showAssignDialog(
    context,
    actions: actions,
    shift: row.shift,
    substitutes: state.substitutes,
  );

  Future<void> _newNeed(BuildContext context, OverviewState state) =>
      showNewNeedDialog(
        context,
        actions: actions,
        staff: state.staff,
        clock: clock,
        newKey: newKey,
      );

  Future<void> _dispatch(BuildContext context, OverviewState state) =>
      showDispatchDialog(
        context,
        cubit: context.read<OverviewCubit>(),
        enable: !state.dispatchEnabled,
      );
}

class _Header extends StatelessWidget {
  const _Header({
    required this.state,
    required this.onNewNeed,
    required this.onDispatch,
  });

  final OverviewState state;
  final VoidCallback onNewNeed;
  final VoidCallback onDispatch;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cubit = context.read<OverviewCubit>();
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _capitalise(longDateText(state.day)),
          key: const Key('day-title'),
          style: text.displaySmall,
        ),
        const SizedBox(height: 2),
        Text(
          AdminTexts.live(state.lastChange),
          style: text.bodyLarge?.copyWith(color: InnhoppColors.inkMuted),
        ),
      ],
    );
    final days = Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: InnhoppColors.surface,
        border: Border.all(color: InnhoppColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: AdminTexts.previousDay,
            onPressed: cubit.previousDay,
            icon: const Icon(Icons.chevron_left),
          ),
          TextButton(
            onPressed: state.day == state.today ? null : cubit.showToday,
            child: const Text(AdminTexts.todayButton),
          ),
          IconButton(
            tooltip: AdminTexts.nextDay,
            onPressed: cubit.nextDay,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
    final buttons = [
      OutlinedButton.icon(
        key: const Key('dispatch'),
        onPressed: state.config == null ? null : onDispatch,
        style: OutlinedButton.styleFrom(
          foregroundColor:
              state.dispatchEnabled
                  ? InnhoppColors.urgentText
                  : InnhoppColors.primary,
          side: BorderSide(
            color:
                state.dispatchEnabled
                    ? InnhoppColors.urgent
                    : InnhoppColors.primary,
            width: 1.5,
          ),
          minimumSize: const Size(0, 48),
        ),
        icon: Icon(state.dispatchEnabled ? Icons.pause : Icons.play_arrow),
        label: Text(
          state.dispatchEnabled ? AdminTexts.pause : AdminTexts.resume,
        ),
      ),
      FilledButton.icon(
        key: const Key('new-need'),
        onPressed: state.staff.isEmpty ? null : onNewNeed,
        style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
        icon: const Icon(Icons.add),
        label: const Text(AdminTexts.newNeed),
      ),
    ];
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        title,
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [days, ...buttons],
        ),
      ],
    );
  }
}

class _PausedBanner extends StatelessWidget {
  const _PausedBanner();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: InnhoppColors.urgentSoft,
      border: Border.all(color: InnhoppColors.urgentBorder),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        const Icon(Icons.pause_circle_outline, color: InnhoppColors.urgentText),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            AdminTexts.paused,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: InnhoppColors.urgentText,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _Counts extends StatelessWidget {
  const _Counts({
    required this.state,
    required this.onOpenEscalation,
    required this.columns,
  });

  final OverviewState state;
  final void Function(String escalationId) onOpenEscalation;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final counts = state.counts;
    final firstEscalation = [
      for (final item in state.escalations) item.escalation.id,
    ];
    final cards = [
      _CountCard(
        label: AdminTexts.countToday,
        value: counts.today,
        color: InnhoppColors.ink,
      ),
      _CountCard(
        label: AdminTexts.countCovered,
        value: counts.coveredAutomatically,
        color: InnhoppColors.primaryPressed,
      ),
      _CountCard(
        label: AdminTexts.countSentOut,
        value: counts.sentOut,
        color: InnhoppColors.urgentText,
      ),
      _CountCard(
        label: AdminTexts.countNeedsYou,
        value: counts.needsYou,
        color: InnhoppColors.urgentText,
        urgent: true,
        link:
            firstEscalation.isEmpty
                ? null
                : TextButton(
                  onPressed: () => onOpenEscalation(firstEscalation.first),
                  child: const Text(AdminTexts.seeEscalation),
                ),
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 16.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in cards) SizedBox(width: width, child: card),
          ],
        );
      },
    );
  }
}

class _CountCard extends StatelessWidget {
  const _CountCard({
    required this.label,
    required this.value,
    required this.color,
    this.urgent = false,
    this.link,
  });

  final String label;
  final int value;
  final Color color;
  final bool urgent;
  final Widget? link;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        color: urgent ? InnhoppColors.urgentSoft : InnhoppColors.surface,
        border: Border.all(
          color: urgent ? InnhoppColors.urgentBorder : InnhoppColors.border,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CapsLabel(label, color: urgent ? InnhoppColors.urgentText : null),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                '$value',
                key: Key('count-$label'),
                style: text.displaySmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (link != null) ...[const SizedBox(width: 8), link!],
            ],
          ),
        ],
      ),
    );
  }
}

class _ShiftTable extends StatelessWidget {
  const _ShiftTable({
    required this.state,
    required this.wide,
    required this.onOpenEscalation,
    required this.onAssign,
  });

  final OverviewState state;
  final bool wide;
  final void Function(String escalationId) onOpenEscalation;
  final void Function(ShiftRow row) onAssign;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cubit = context.read<OverviewCubit>();
    final shown = state.shown;
    Widget filter(ShiftFilter value, String label) => Padding(
      padding: const EdgeInsets.only(left: 8),
      child: ChoiceChip(
        key: Key('filter-${value.name}'),
        label: Text(label),
        selected: state.filter == value,
        onSelected: (_) => cubit.setFilter(value),
      ),
    );
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 14, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(AdminTexts.shifts, style: text.titleLarge),
                ),
                filter(ShiftFilter.all, AdminTexts.filterAll),
                filter(ShiftFilter.open, AdminTexts.filterOpen),
                filter(ShiftFilter.covered, AdminTexts.filterCovered),
              ],
            ),
          ),
          const Divider(height: 1),
          if (wide)
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
              child: _columns(
                time: const CapsLabel(AdminTexts.columnTime),
                what: const CapsLabel(AdminTexts.columnWhat),
                status: const CapsLabel(AdminTexts.columnStatus),
                who: const CapsLabel(AdminTexts.columnWho),
                action: const SizedBox(),
              ),
            ),
          if (wide) const Divider(height: 1),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.all(22),
              child: Text(
                state.rows.isEmpty
                    ? AdminTexts.noShifts
                    : AdminTexts.noShiftsFiltered,
                style: text.bodyLarge?.copyWith(color: InnhoppColors.inkMuted),
              ),
            ),
          for (final row in shown)
            _Row(
              row: row,
              state: state,
              wide: wide,
              onOpenEscalation: onOpenEscalation,
              onAssign: onAssign,
            ),
        ],
      ),
    );
  }
}

Widget _columns({
  required Widget time,
  required Widget what,
  required Widget status,
  required Widget who,
  required Widget action,
}) => Row(
  crossAxisAlignment: CrossAxisAlignment.center,
  children: [
    SizedBox(width: 110, child: time),
    const SizedBox(width: 16),
    Expanded(flex: 13, child: what),
    const SizedBox(width: 16),
    Expanded(
      flex: 9,
      child: Align(alignment: Alignment.centerLeft, child: status),
    ),
    const SizedBox(width: 16),
    Expanded(flex: 14, child: who),
    const SizedBox(width: 16),
    SizedBox(
      width: 150,
      child: Align(alignment: Alignment.centerRight, child: action),
    ),
  ],
);

class _Row extends StatelessWidget {
  const _Row({
    required this.row,
    required this.state,
    required this.wide,
    required this.onOpenEscalation,
    required this.onAssign,
  });

  final ShiftRow row;
  final OverviewState state;
  final bool wide;
  final void Function(String escalationId) onOpenEscalation;
  final void Function(ShiftRow row) onAssign;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final shift = row.shift.data;
    final escalated = shift.status == ShiftStatus.escalated;
    final escalationId = row.escalationId;
    final faded =
        shift.status == ShiftStatus.withdrawn ||
        shift.status == ShiftStatus.cancelled;
    final time = Text(
      '${clockText(shift.startsAt)}\n${clockText(shift.endsAt)}',
      style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
    );
    final reported = AdminTexts.reported(
      awayName: row.awayName,
      reportedAt: row.reportedAt,
      source: row.source,
      day: state.day,
    );
    final what = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          shiftTitleText(shift),
          style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (reported.isNotEmpty)
          Text(
            reported,
            style: text.bodySmall?.copyWith(color: InnhoppColors.inkMuted),
          ),
      ],
    );
    final who = Text(
      AdminTexts.detail(
        shift: shift,
        substituteName: row.substituteName,
        wave: row.wave,
        asked: row.asked,
        now: state.now,
      ),
      style: text.bodyMedium?.copyWith(
        color:
            escalated ? InnhoppColors.urgentText : InnhoppColors.inkSecondary,
      ),
    );
    final Widget action;
    if (escalated && escalationId != null) {
      action = FilledButton(
        key: Key('solve-${row.shift.id}'),
        style: FilledButton.styleFrom(backgroundColor: InnhoppColors.urgent),
        onPressed: () => onOpenEscalation(escalationId),
        child: const Text(AdminTexts.solveNow),
      );
    } else if (row.canAssign) {
      action = OutlinedButton(
        key: Key('assign-${row.shift.id}'),
        onPressed: () => onAssign(row),
        child: const Text(AdminTexts.assign),
      );
    } else {
      action = const SizedBox();
    }
    final content =
        wide
            ? _columns(
              time: time,
              what: what,
              status: ShiftStatusChip(status: shift.status),
              who: who,
              action: action,
            )
            : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      timeRangeText(shift.startsAt, shift.endsAt),
                      style: text.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    ShiftStatusChip(status: shift.status),
                  ],
                ),
                const SizedBox(height: 6),
                what,
                const SizedBox(height: 4),
                who,
                if (action is! SizedBox) ...[const SizedBox(height: 8), action],
              ],
            );
    return Opacity(
      opacity: faded ? 0.55 : 1,
      child: Container(
        key: Key('row-${row.shift.id}'),
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
        decoration: BoxDecoration(
          color: escalated ? const Color(0xFFFFF8F3) : null,
          border: const Border(
            bottom: BorderSide(color: InnhoppColors.divider),
          ),
        ),
        child: content,
      ),
    );
  }
}

class _Activity extends StatelessWidget {
  const _Activity({required this.state});

  final OverviewState state;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AdminCard(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(AdminTexts.activity, style: text.titleLarge),
              ),
              const Icon(Icons.circle, size: 8, color: InnhoppColors.primary),
              const SizedBox(width: 6),
              Text(
                AdminTexts.activityLive,
                style: text.labelMedium?.copyWith(color: InnhoppColors.primary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (state.activity.isEmpty)
            Text(
              AdminTexts.noActivity,
              style: text.bodyMedium?.copyWith(color: InnhoppColors.inkMuted),
            ),
          for (final item in state.activity)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 48,
                    child: Text(
                      clockText(item.at),
                      style: text.bodySmall?.copyWith(
                        color: InnhoppColors.inkMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(child: Text(item.text, style: text.bodyMedium)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Inbox extends StatefulWidget {
  const _Inbox({required this.state});

  final OverviewState state;

  @override
  State<_Inbox> createState() => _InboxState();
}

class _InboxState extends State<_Inbox> {
  final _closing = <String>{};
  bool _failed = false;

  Future<void> _close(String taskId) async {
    final cubit = context.read<OverviewCubit>();
    setState(() {
      _closing.add(taskId);
      _failed = false;
    });
    try {
      await cubit.closeTask(taskId);
    } on ActionFailure {
      if (mounted) setState(() => _failed = true);
    }
    if (mounted) setState(() => _closing.remove(taskId));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final state = widget.state;
    return AdminCard(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(AdminTexts.inbox, style: text.titleLarge),
          const SizedBox(height: 8),
          if (_failed)
            Text(
              AdminTexts.actionFailed,
              style: text.bodySmall?.copyWith(color: InnhoppColors.urgentText),
            ),
          for (final task in state.tasks)
            Padding(
              key: Key('task-${task.id}'),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      AdminTexts.task(
                        task.data,
                        task.data.substituteId == null
                            ? null
                            : state.substituteNames[task.data.substituteId],
                      ),
                      style: text.bodyMedium,
                    ),
                  ),
                  TextButton(
                    onPressed:
                        _closing.contains(task.id)
                            ? null
                            : () => _close(task.id),
                    child: const Text(AdminTexts.closeTask),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

String _capitalise(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
