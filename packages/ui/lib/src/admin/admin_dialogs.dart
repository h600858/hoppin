import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../substitute/formatting.dart';
import '../theme/innhopp_theme.dart';
import 'admin_texts.dart';
import 'assign_cubit.dart';
import 'new_need_cubit.dart';
import 'overview_cubit.dart';

/// «Tildel manuelt» from the table (decisions/0021, 1a and 2a).
Future<void> showAssignDialog(
  BuildContext context, {
  required AdminActions actions,
  required Doc<Shift> shift,
  required List<Doc<Substitute>> substitutes,
}) => showDialog<void>(
  context: context,
  builder:
      (context) => BlocProvider(
        create:
            (_) => AssignCubit(
              actions: actions,
              shiftId: shift.id,
              substitutes: substitutes,
            ),
        child: _AssignDialog(shift: shift.data),
      ),
);

class _AssignDialog extends StatelessWidget {
  const _AssignDialog({required this.shift});

  final Shift shift;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return BlocBuilder<AssignCubit, AssignState>(
      builder: (context, state) {
        final cubit = context.read<AssignCubit>();
        if (state.status == AssignStatus.assigned) {
          return AlertDialog(
            title: const Text(AdminTexts.assignTitle),
            content: Text(AdminTexts.assigned(state.assignedName ?? '')),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ],
          );
        }
        final matches = cubit.matches;
        final message = switch (state.status) {
          AssignStatus.refused => AdminTexts.assignmentRefusal(state.refusal!),
          AssignStatus.failed => AdminTexts.actionFailed,
          _ => null,
        };
        return AlertDialog(
          title: const Text(AdminTexts.assignTitle),
          content: SizedBox(
            width: 480,
            height: 460,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${shiftTitleText(shift)} · '
                  '${timeRangeText(shift.startsAt, shift.endsAt)}',
                  style: text.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  AdminTexts.assignBody,
                  style: text.bodyMedium?.copyWith(
                    color: InnhoppColors.inkSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('search'),
                  autofocus: true,
                  onChanged: cubit.search,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: AdminTexts.searchSubstitute,
                  ),
                ),
                if (message != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    message,
                    key: const Key('assign-message'),
                    style: text.bodyMedium?.copyWith(
                      color: InnhoppColors.urgentText,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Expanded(
                  child:
                      matches.isEmpty
                          ? Text(
                            AdminTexts.noSubstitutes,
                            style: text.bodyMedium,
                          )
                          : ListView(
                            children: [
                              for (final s in matches)
                                ListTile(
                                  key: Key('candidate-${s.id}'),
                                  contentPadding: EdgeInsets.zero,
                                  leading: CircleAvatar(
                                    backgroundColor: InnhoppColors.primarySoft,
                                    child: Text(
                                      initialsOf(s.data.name),
                                      style: text.labelLarge?.copyWith(
                                        color: InnhoppColors.primaryPressed,
                                      ),
                                    ),
                                  ),
                                  title: Text(s.data.name),
                                  subtitle: Text(
                                    s.data.roles.map(jobRoleText).join(', '),
                                  ),
                                  trailing: FilledButton(
                                    onPressed:
                                        state.status == AssignStatus.sending
                                            ? null
                                            : () => cubit.assign(s),
                                    child: const Text(AdminTexts.assignButton),
                                  ),
                                ),
                            ],
                          ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(AdminTexts.cancel),
            ),
          ],
        );
      },
    );
  }
}

/// «Pause all utsending», or on again, with the reason for the log.
Future<void> showDispatchDialog(
  BuildContext context, {
  required OverviewCubit cubit,
  required bool enable,
}) => showDialog<void>(
  context: context,
  builder: (context) => _DispatchDialog(cubit: cubit, enable: enable),
);

class _DispatchDialog extends StatefulWidget {
  const _DispatchDialog({required this.cubit, required this.enable});

  final OverviewCubit cubit;
  final bool enable;

  @override
  State<_DispatchDialog> createState() => _DispatchDialogState();
}

class _DispatchDialogState extends State<_DispatchDialog> {
  final _reason = TextEditingController();
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    String? message;
    try {
      final refusal = await widget.cubit.setDispatch(
        enabled: widget.enable,
        reason: _reason.text,
      );
      message = refusal == null ? null : AdminTexts.configRefusal(refusal);
    } on ActionFailure {
      message = AdminTexts.actionFailed;
    }
    if (!mounted) return;
    if (message == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _message = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final message = _message;
    return AlertDialog(
      title: Text(
        widget.enable ? AdminTexts.resumeTitle : AdminTexts.pauseTitle,
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.enable ? AdminTexts.resumeBody : AdminTexts.pauseBody),
            const SizedBox(height: 16),
            TextField(
              key: const Key('reason'),
              controller: _reason,
              autofocus: true,
              maxLength: 500,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: AdminTexts.reasonLabel,
              ),
            ),
            if (message != null)
              Text(
                message,
                style: text.bodyMedium?.copyWith(
                  color: InnhoppColors.urgentText,
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text(AdminTexts.cancel),
        ),
        FilledButton(
          key: const Key('confirm-dispatch'),
          onPressed:
              _busy || _reason.text.trim().isEmpty ? null : () => _save(),
          child: Text(
            widget.enable ? AdminTexts.confirmResume : AdminTexts.confirmPause,
          ),
        ),
      ],
    );
  }
}

/// «Nytt behov» (decisions/0021, 4a).
Future<void> showNewNeedDialog(
  BuildContext context, {
  required AdminActions actions,
  required List<Doc<Staff>> staff,
  DateTime Function()? clock,
  String Function()? newKey,
}) => showDialog<void>(
  context: context,
  builder:
      (context) => BlocProvider(
        create:
            (_) => NewNeedCubit(actions: actions, clock: clock, newKey: newKey),
        child: _NewNeedDialog(staff: staff, clock: clock ?? DateTime.now),
      ),
);

class _NewNeedDialog extends StatelessWidget {
  const _NewNeedDialog({required this.staff, required this.clock});

  final List<Doc<Staff>> staff;
  final DateTime Function() clock;

  Future<LocalDate?> _pickDate(BuildContext context, LocalDate initial) async {
    final today = startOfLocalDay(localDateOf(clock()));
    final picked = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      initialDate: startOfLocalDay(initial),
    );
    return picked == null
        ? null
        : LocalDate(picked.year, picked.month, picked.day);
  }

  Future<LocalTime?> _pickTime(BuildContext context, LocalTime initial) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial.hour, minute: initial.minute),
    );
    return picked == null ? null : LocalTime(picked.hour, picked.minute);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return BlocBuilder<NewNeedCubit, NewNeedState>(
      builder: (context, state) {
        final cubit = context.read<NewNeedCubit>();
        if (state.status == NeedStatus.sent) {
          return AlertDialog(
            title: const Text(AdminTexts.needTitle),
            content: Text(
              AdminTexts.needCreated(state.receipt?.shiftIds.length ?? 0),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ],
          );
        }
        final message = switch (state.status) {
          NeedStatus.refused => AdminTexts.absenceRefusal(state.refusal!),
          NeedStatus.failed => AdminTexts.actionFailed,
          _ => null,
        };
        final lastDate = state.lastDate;
        return AlertDialog(
          title: const Text(AdminTexts.needTitle),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    key: const Key('staff'),
                    value: state.staffId,
                    decoration: const InputDecoration(
                      labelText: AdminTexts.needWho,
                    ),
                    hint: const Text(AdminTexts.pickStaff),
                    items: [
                      for (final s in staff)
                        DropdownMenuItem(value: s.id, child: Text(s.data.name)),
                    ],
                    onChanged: (id) {
                      if (id != null) cubit.chooseStaff(id);
                    },
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    key: const Key('need-day'),
                    onPressed: () async {
                      final date = await _pickDate(context, state.date);
                      if (date != null) cubit.chooseDate(date);
                    },
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: Text(
                      '${AdminTexts.needDay}: '
                      '${dayHeadingText(state.date, localDateOf(clock()))}',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (span, label) in [
                        (NeedSpan.wholeDay, AdminTexts.wholeDay),
                        (NeedSpan.hours, AdminTexts.hours),
                        (NeedSpan.severalDays, AdminTexts.severalDays),
                      ])
                        ChoiceChip(
                          key: Key('span-${span.name}'),
                          label: Text(label),
                          selected: state.span == span,
                          onSelected: (_) => cubit.chooseSpan(span),
                        ),
                    ],
                  ),
                  if (state.span == NeedSpan.hours) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            key: const Key('need-from'),
                            onPressed: () async {
                              final time = await _pickTime(context, state.from);
                              if (time != null) cubit.chooseFrom(time);
                            },
                            child: Text(
                              '${AdminTexts.from} ${localTimeText(state.from)}',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton(
                            key: const Key('need-to'),
                            onPressed: () async {
                              final time = await _pickTime(context, state.to);
                              if (time != null) cubit.chooseTo(time);
                            },
                            child: Text(
                              '${AdminTexts.to} ${localTimeText(state.to)}',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (state.span == NeedSpan.severalDays) ...[
                    const SizedBox(height: 12),
                    OutlinedButton(
                      key: const Key('need-last'),
                      onPressed: () async {
                        final date = await _pickDate(
                          context,
                          lastDate ?? addDays(state.date, 1),
                        );
                        if (date != null) cubit.chooseLastDate(date);
                      },
                      child: Text(
                        lastDate == null
                            ? AdminTexts.lastDay
                            : '${AdminTexts.lastDay} ${longDateText(lastDate)}',
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('need-note'),
                    maxLength: 300,
                    maxLines: 2,
                    onChanged: cubit.setNote,
                    decoration: const InputDecoration(
                      labelText: AdminTexts.noteLabel,
                      hintText: AdminTexts.noteHint,
                    ),
                  ),
                  Text(
                    AdminTexts.noteWarning,
                    style: text.bodySmall?.copyWith(
                      color: InnhoppColors.urgentText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('need-comment'),
                    maxLength: 500,
                    maxLines: 2,
                    onChanged: cubit.setComment,
                    decoration: const InputDecoration(
                      labelText: AdminTexts.commentLabel,
                      hintText: AdminTexts.commentHint,
                    ),
                  ),
                  if (message != null)
                    Text(
                      message,
                      key: const Key('need-message'),
                      style: text.bodyMedium?.copyWith(
                        color: InnhoppColors.urgentText,
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed:
                  state.status == NeedStatus.sending
                      ? null
                      : () => Navigator.of(context).pop(),
              child: const Text(AdminTexts.cancel),
            ),
            FilledButton(
              key: const Key('create-need'),
              onPressed:
                  state.status == NeedStatus.sending || !state.complete
                      ? null
                      : cubit.send,
              child: Text(
                state.status == NeedStatus.sending
                    ? AdminTexts.sending
                    : AdminTexts.createNeed,
              ),
            ),
          ],
        );
      },
    );
  }
}
