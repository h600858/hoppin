import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../theme/innhopp_theme.dart';
import 'formatting.dart';
import 'offer_answer_cubit.dart';
import 'substitute_texts.dart';

/// The offer (sketch 02): what, when and where, why she was asked, the
/// countdown, and the answers. Draws [OfferAnswerCubit].
class OfferView extends StatelessWidget {
  const OfferView({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(SubstituteTexts.offerTitle),
        leading: IconButton(
          tooltip: SubstituteTexts.close,
          icon: const Icon(Icons.close),
          onPressed: onClose,
        ),
      ),
      body: SafeArea(
        child: BlocBuilder<OfferAnswerCubit, OfferAnswerState>(
          builder:
              (context, state) => switch (state) {
                OfferLoading() => const Center(
                  child: CircularProgressIndicator(),
                ),
                OfferNotFound() => _Message(
                  title: SubstituteTexts.notFound,
                  body: SubstituteTexts.notFoundBody,
                  onClose: onClose,
                ),
                OfferReady() => _Ready(state: state, onClose: onClose),
              },
        ),
      ),
    );
  }
}

class _Ready extends StatelessWidget {
  const _Ready({required this.state, required this.onClose});

  final OfferReady state;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final details = state.details;
    final (title, body) = switch (state.phase) {
      OfferPhase.open => (SubstituteTexts.canYou, null),
      OfferPhase.yours => (SubstituteTexts.yours, SubstituteTexts.seeYou),
      OfferPhase.declined => (
        SubstituteTexts.declined,
        SubstituteTexts.declinedBody,
      ),
      OfferPhase.undone => (SubstituteTexts.undone, SubstituteTexts.undoneBody),
      OfferPhase.taken => (SubstituteTexts.taken, SubstituteTexts.takenBody),
      OfferPhase.closed => (SubstituteTexts.closed, SubstituteTexts.closedBody),
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      children: [
        if (details.schoolName.isNotEmpty)
          Text(
            details.schoolName.toUpperCase(),
            style: text.labelMedium?.copyWith(color: InnhoppColors.primary),
          ),
        const SizedBox(height: 8),
        Text(title, style: text.displaySmall),
        if (body != null) ...[
          const SizedBox(height: 8),
          Text(
            body,
            style: text.bodyLarge?.copyWith(color: InnhoppColors.inkSecondary),
          ),
        ],
        const SizedBox(height: 20),
        _ShiftCard(
          details: details,
          showReasons: state.phase == OfferPhase.open,
        ),
        const SizedBox(height: 20),
        if (state.failed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              SubstituteTexts.sendFailed,
              style: text.bodyMedium?.copyWith(color: InnhoppColors.urgentText),
            ),
          ),
        ..._actions(context),
      ],
    );
  }

  List<Widget> _actions(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cubit = context.read<OfferAnswerCubit>();
    final busy = state.sending != null;
    switch (state.phase) {
      case OfferPhase.open:
        final deadline = state.deadline!;
        return [
          Text(
            SubstituteTexts.answerWithin(deadline.difference(state.now)),
            style: text.bodyMedium?.copyWith(
              color: InnhoppColors.urgentText,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : cubit.accept,
            child:
                state.sending == OfferAction.accept
                    ? const Text(SubstituteTexts.sending)
                    : const Text(SubstituteTexts.yes),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: busy ? null : () => cubit.decline(DeclineReason.cannot),
            child: const Text(SubstituteTexts.no),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed:
                busy ? null : () => cubit.decline(DeclineReason.wholeDay),
            child: const Text(SubstituteTexts.noWholeDay),
          ),
        ];
      case OfferPhase.yours:
        final undoUntil = state.undoUntil;
        return [
          if (undoUntil != null) ...[
            Text(
              SubstituteTexts.undoWithin(undoUntil.difference(state.now)),
              style: text.bodyMedium,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: busy ? null : cubit.undo,
              child: const Text(SubstituteTexts.undo),
            ),
            const SizedBox(height: 12),
          ],
          FilledButton(
            onPressed: onClose,
            child: const Text(SubstituteTexts.close),
          ),
        ];
      case OfferPhase.declined:
      case OfferPhase.undone:
      case OfferPhase.taken:
      case OfferPhase.closed:
        return [
          FilledButton(
            onPressed: onClose,
            child: const Text(SubstituteTexts.close),
          ),
        ];
    }
  }
}

class _ShiftCard extends StatelessWidget {
  const _ShiftCard({required this.details, required this.showReasons});

  final OfferDetails details;
  final bool showReasons;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final shift = details.shift;
    final label = text.labelMedium?.copyWith(color: InnhoppColors.inkMuted);
    final where = [
      if (details.schoolName.isNotEmpty) details.schoolName,
      if (roomsText(shift) case final rooms?) rooms,
    ].join(' · ');
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: InnhoppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: InnhoppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('KLASSE OG FAG', style: label),
          const SizedBox(height: 2),
          Text(shiftTitleText(shift), style: text.titleLarge),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('DAG', style: label),
                    Text(shortDateText(shift.date), style: text.titleMedium),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('TID', style: label),
                    Text(
                      timeRangeText(shift.startsAt, shift.endsAt),
                      style: text.titleMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (where.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('STED', style: label),
            Text(where, style: text.bodyLarge),
          ],
          if (shift.substituteNote case final note?) ...[
            const SizedBox(height: 12),
            Text(SubstituteTexts.noteFromTeacher.toUpperCase(), style: label),
            const SizedBox(height: 2),
            Text(note, key: const Key('teacher-note'), style: text.bodyLarge),
          ],
          if (showReasons && details.offer.reasons.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(SubstituteTexts.goodToKnow.toUpperCase(), style: label),
            for (final reason in details.offer.reasons)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(reason, style: text.bodyMedium),
              ),
          ],
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.title,
    required this.body,
    required this.onClose,
  });

  final String title;
  final String body;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: text.displaySmall),
          const SizedBox(height: 8),
          Text(body, style: text.bodyLarge),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: onClose,
            child: const Text(SubstituteTexts.close),
          ),
        ],
      ),
    );
  }
}
