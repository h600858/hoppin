import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../auth/auth_cubit.dart';
import '../substitute/formatting.dart';
import '../substitute/substitute_widgets.dart';
import '../theme/innhopp_theme.dart';
import 'staff_home_cubit.dart';
import 'staff_texts.dart';

/// The start page for staff (step 10B): her absences with how much is
/// covered, and the big «Meld fravær». No bottom navigation: this is the one
/// thing staff do in the app (decisions/0019). Logg ut is in the menu.
class StaffHomeView extends StatelessWidget {
  const StaffHomeView({
    super.key,
    required this.onReport,
    required this.onOpenAbsence,
  });

  final VoidCallback onReport;
  final void Function(String absenceId) onOpenAbsence;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Innhopp'),
        actions: [
          PopupMenuButton<String>(
            tooltip: StaffTexts.menu,
            onSelected: (_) => context.read<AuthCubit>().signOut(),
            itemBuilder:
                (context) => const [
                  PopupMenuItem(
                    value: 'sign-out',
                    child: Text(StaffTexts.signOut),
                  ),
                ],
          ),
        ],
      ),
      body: SafeArea(
        child: BlocBuilder<StaffHomeCubit, StaffHomeState>(
          builder: (context, state) {
            if (state.status == StaffHomeStatus.loading) {
              return const Center(child: CircularProgressIndicator());
            }
            if (state.status == StaffHomeStatus.failed) {
              return FailedMessage(
                text: StaffTexts.loadFailed,
                retryText: StaffTexts.retry,
                onRetry: context.read<StaffHomeCubit>().retry,
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (state.name.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                    child: Text(
                      StaffTexts.hello(state.name),
                      style: text.titleMedium?.copyWith(
                        color: InnhoppColors.inkSecondary,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
                  child: Text(StaffTexts.homeTitle, style: text.displaySmall),
                ),
                FilledButton.icon(
                  key: const Key('report'),
                  onPressed: onReport,
                  icon: const Icon(Icons.add),
                  label: const Text(StaffTexts.report),
                ),
                const SizedBox(height: 20),
                if (state.current.isEmpty)
                  Text(StaffTexts.nothingReported, style: text.bodyLarge),
                for (final item in state.current)
                  _AbsenceCard(item: item, onTap: onOpenAbsence),
                if (state.recent.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                    child: Text(
                      StaffTexts.recent,
                      style: text.titleSmall?.copyWith(
                        color: InnhoppColors.inkMuted,
                      ),
                    ),
                  ),
                  for (final item in state.recent)
                    _AbsenceCard(item: item, onTap: onOpenAbsence),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AbsenceCard extends StatelessWidget {
  const _AbsenceCard({required this.item, required this.onTap});

  final AbsenceItem item;
  final void Function(String absenceId) onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final absence = item.absence.data;
    final withdrawn = absence.status == AbsenceStatus.withdrawn;
    final total = item.lessonCount;
    final covered = item.coveredLessonCount;
    return Card(
      key: Key('absence-${item.absence.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: withdrawn ? InnhoppColors.surfaceMuted : InnhoppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: InnhoppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => onTap(item.absence.id),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      periodText(absence.startsAt, absence.endsAt),
                      style: text.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      withdrawn
                          ? StaffTexts.withdrawnLabel
                          : StaffTexts.coveredCount(covered, total),
                      style: text.bodyMedium?.copyWith(
                        color:
                            !withdrawn && total > 0 && covered == total
                                ? InnhoppColors.primary
                                : InnhoppColors.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: InnhoppColors.inkMuted),
            ],
          ),
        ),
      ),
    );
  }
}
