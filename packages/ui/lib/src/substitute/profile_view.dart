import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../auth/auth_cubit.dart';
import '../theme/innhopp_theme.dart';
import 'formatting.dart';
import 'profile_cubit.dart';
import 'substitute_texts.dart';
import 'substitute_widgets.dart';

/// "Min profil" (step 9B2, sketch 04): who she is, what she can teach, when
/// she wants to work, what the system knows about her, and the way to set
/// herself unavailable. Draws [ProfileCubit].
///
/// What she can teach is set by the school and only shown here. When she
/// wants to work is hers to change, on its own page.
class ProfileView extends StatelessWidget {
  const ProfileView({
    super.key,
    required this.onEditPreferences,
    required this.onSetUnavailable,
    required this.onOpenMyData,
    this.today,
  });

  final VoidCallback onEditPreferences;
  final VoidCallback onSetUnavailable;
  final VoidCallback onOpenMyData;

  /// For the police certificate. The phone's date otherwise.
  final LocalDate? today;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return BlocBuilder<ProfileCubit, ProfileState>(
      builder: (context, state) {
        final profile = state.profile;
        if (state.status == ProfileStatus.failed) {
          return FailedMessage(
            text: SubstituteTexts.profileFailed,
            retryText: SubstituteTexts.retry,
            onRetry: context.read<ProfileCubit>().retry,
          );
        }
        if (state.status == ProfileStatus.loading || profile == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text(
                SubstituteTexts.profileTitle,
                style: text.displaySmall,
              ),
            ),
            _WhoCard(
              profile: profile,
              schoolNames: state.schoolNames,
              today: today ?? localDateOf(DateTime.now()),
            ),
            _TeachCard(profile: profile),
            _WhenCard(
              preferences: profile.preferences,
              onEdit: onEditPreferences,
            ),
            _KnowsCard(stats: state.stats, onOpenMyData: onOpenMyData),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: onSetUnavailable,
              style: OutlinedButton.styleFrom(
                foregroundColor: InnhoppColors.urgentText,
                side: const BorderSide(color: InnhoppColors.urgentBorder),
              ),
              child: const Text(SubstituteTexts.setUnavailable),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => context.read<AuthCubit>().signOut(),
              child: const Text(SubstituteTexts.signOut),
            ),
          ],
        );
      },
    );
  }
}

class _WhoCard extends StatelessWidget {
  const _WhoCard({
    required this.profile,
    required this.schoolNames,
    required this.today,
  });

  final Substitute profile;
  final List<String> schoolNames;
  final LocalDate today;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final certificate = profile.qualifications.policeCertificate;
    final valid =
        certificate != null && certificate.expiresOn.compareTo(today) >= 0;
    final police =
        certificate == null
            ? SubstituteTexts.policeMissing
            : valid
            ? SubstituteTexts.policeValid(certificate.expiresOn)
            : SubstituteTexts.policeExpired(certificate.expiresOn);
    return InfoCard(
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: InnhoppColors.primarySoft,
              child: Text(
                initialsOf(profile.name),
                style: text.titleMedium?.copyWith(color: InnhoppColors.primary),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(profile.name, style: text.titleLarge),
                  Text(
                    SubstituteTexts.roleLine(schoolNames),
                    style: text.bodyMedium?.copyWith(
                      color: InnhoppColors.inkSecondary,
                    ),
                  ),
                  Text(
                    police,
                    style: text.bodyMedium?.copyWith(
                      color:
                          valid
                              ? InnhoppColors.primary
                              : InnhoppColors.urgentText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TeachCard extends StatelessWidget {
  const _TeachCard({required this.profile});

  final Substitute profile;

  @override
  Widget build(BuildContext context) {
    final labels = [
      for (final subject in profile.qualifications.teachingSubjects)
        teachingText(subject),
      for (final role in profile.roles)
        if (role != Role.laerer) jobRoleText(role),
    ];
    return InfoCard(
      label: SubstituteTexts.canTeach,
      children: [
        if (labels.isEmpty)
          Text(
            SubstituteTexts.nothingToTeach,
            style: Theme.of(context).textTheme.bodyMedium,
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final label in labels) LabelChip(text: label)],
          ),
      ],
    );
  }
}

class _WhenCard extends StatelessWidget {
  const _WhenCard({required this.preferences, required this.onEdit});

  final SubstitutePreferences preferences;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InfoCard(
      label: SubstituteTexts.whenWork,
      children: [
        Row(
          children: [
            for (var day = 1; day <= 5; day++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: _DayBox(
                    key: Key('when-day-$day'),
                    text: weekdayNumberShortText(day),
                    on: preferences.weekdays.contains(day),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          SubstituteTexts.workSummary(preferences),
          style: text.bodyMedium?.copyWith(color: InnhoppColors.inkSecondary),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: onEdit,
            child: const Text(SubstituteTexts.edit),
          ),
        ),
      ],
    );
  }
}

class _DayBox extends StatelessWidget {
  const _DayBox({super.key, required this.text, required this.on});

  final String text;
  final bool on;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: on ? InnhoppColors.primary : InnhoppColors.neutralSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: on ? Colors.white : InnhoppColors.neutralText,
        ),
      ),
    );
  }
}

/// The classes she knows best: the most visits first, at most three.
List<String> knownClasses(SubstituteStats stats) {
  final visits = [...stats.classVisits]..sort((a, b) {
    final byCount = b.dates.length.compareTo(a.dates.length);
    return byCount != 0 ? byCount : a.className.compareTo(b.className);
  });
  return [
    for (final v in visits.take(3))
      if (v.dates.isNotEmpty) v.className,
  ];
}

/// "82 %", or null without offers.
String? yesShareText(SubstituteStats stats) {
  if (stats.offersTotal == 0) return null;
  final share = (stats.offersAccepted * 100 / stats.offersTotal).round();
  return '$share %';
}

class _KnowsCard extends StatelessWidget {
  const _KnowsCard({required this.stats, required this.onOpenMyData});

  final SubstituteStats? stats;
  final VoidCallback onOpenMyData;

  @override
  Widget build(BuildContext context) {
    final stats = this.stats;
    final classes = stats == null ? const <String>[] : knownClasses(stats);
    final share = stats == null ? null : yesShareText(stats);
    return InfoCard(
      label: SubstituteTexts.whatWeKnow,
      children: [
        if (stats == null)
          Text(
            SubstituteTexts.noHistory,
            style: Theme.of(context).textTheme.bodyMedium,
          )
        else ...[
          FactRow(
            label: SubstituteTexts.assignmentsLast30,
            value: '${stats.assignmentsLast30Days}',
          ),
          if (share != null)
            FactRow(label: SubstituteTexts.saidYes, value: share),
          if (classes.isNotEmpty)
            FactRow(
              label: SubstituteTexts.knownClasses,
              value: classes.join(', '),
            ),
        ],
        const SizedBox(height: 4),
        TextButton(
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          onPressed: onOpenMyData,
          child: const Text(SubstituteTexts.seeAll),
        ),
      ],
    );
  }
}
