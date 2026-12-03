import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../theme/innhopp_theme.dart';
import 'formatting.dart';
import 'my_data_cubit.dart';
import 'profile_view.dart' show knownClasses, yesShareText;
import 'substitute_texts.dart';
import 'substitute_widgets.dart';

/// «Alt som er lagret om meg» (step 9B2, plan 10, open-questions 29):
/// everything the system stores about her, as the myData callable gives it.
/// Plain lists, no editing: she asks the school to correct what is wrong.
class MyDataView extends StatelessWidget {
  const MyDataView({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(SubstituteTexts.myDataTitle),
        leading: IconButton(
          tooltip: SubstituteTexts.close,
          icon: const Icon(Icons.close),
          onPressed: onClose,
        ),
      ),
      body: SafeArea(
        child: BlocBuilder<MyDataCubit, MyDataState>(
          builder:
              (context, state) => switch (state) {
                MyDataLoading() => const Center(
                  child: CircularProgressIndicator(),
                ),
                MyDataFailed() => FailedMessage(
                  text: SubstituteTexts.myDataFailed,
                  retryText: SubstituteTexts.retry,
                  onRetry: context.read<MyDataCubit>().load,
                ),
                MyDataReady(:final data) => _Everything(data: data),
              },
        ),
      ),
    );
  }
}

/// "5A · Norsk", or the role, for a shift as myData gives it.
String myShiftTitle(MyShift shift) {
  final subjects = [for (final s in shift.subjects) subjectText(s)];
  final subjectPart = switch (subjects.length) {
    0 => '',
    1 => subjects.single,
    _ =>
      '${subjects.sublist(0, subjects.length - 1).join(', ')} og ${subjects.last.toLowerCase()}',
  };
  final parts = [
    shift.classNames.join(', '),
    subjectPart,
  ].where((p) => p.isNotEmpty);
  return parts.isEmpty ? jobRoleText(shift.role) : parts.join(' · ');
}

/// "Tor 19. nov 08:30 til 14:00 · Bjørkelia skole".
String myShiftWhen(MyShift shift) =>
    '${shortDateText(localDateOf(shift.startsAt))} '
    '${timeRangeText(shift.startsAt, shift.endsAt)} · ${shift.schoolName}';

String _share(double? rate) =>
    rate == null ? SubstituteTexts.noneYet : '${(rate * 100).round()} %';

class _Everything extends StatelessWidget {
  const _Everything({required this.data});

  final MyData data;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final profile = data.profile;
    final stats = data.stats;
    final certificate = profile.qualifications.policeCertificate;
    final p = profile.preferences;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(SubstituteTexts.myDataIntro, style: text.bodyLarge),
        ),
        InfoCard(
          label: SubstituteTexts.sectionProfile,
          children: [
            FactRow(label: 'Navn', value: profile.name),
            FactRow(label: 'Telefon', value: profile.phone),
            if (profile.email case final email?)
              FactRow(label: 'E-post', value: email),
            FactRow(
              label: 'Roller',
              value: [for (final r in profile.roles) jobRoleText(r)].join(', '),
            ),
            FactRow(
              label: 'Lærerutdanning',
              value: profile.qualifications.teacherEducation ? 'Ja' : 'Nei',
            ),
            for (final subject in profile.qualifications.teachingSubjects)
              FactRow(
                label: teachingText(subject),
                value: 'nivå ${subject.level}',
              ),
            FactRow(
              label: 'Politiattest',
              value:
                  certificate == null
                      ? 'Ingen'
                      : '${numericDateText(certificate.issuedOn)} til '
                          '${numericDateText(certificate.expiresOn)}',
            ),
            FactRow(
              label: 'Dager',
              value: [
                for (final d in p.weekdays) weekdayNumberShortText(d),
              ].join(', '),
            ),
            FactRow(
              label: 'Tid',
              value:
                  '${localTimeText(p.earliestStart)} til '
                  '${localTimeText(p.latestEnd)}',
            ),
            FactRow(label: 'Maks dager i uka', value: '${p.maxDaysPerWeek}'),
            if (p.preferredGrades.isNotEmpty)
              FactRow(label: 'Trinn', value: gradesText(p.preferredGrades)),
            FactRow(
              label: 'Varsling',
              value: SubstituteTexts.channelText(p.notificationChannel),
            ),
            if (profile.classBlocks.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(SubstituteTexts.blockedClasses, style: text.titleSmall),
              for (final block in profile.classBlocks)
                _Line(
                  title:
                      '${block.className}, fra ${numericDateText(block.since)}',
                  detail: block.reason,
                ),
            ],
          ],
        ),
        InfoCard(
          label: SubstituteTexts.sectionStats,
          children: [
            if (stats == null)
              Text(SubstituteTexts.noHistory, style: text.bodyMedium)
            else ...[
              FactRow(label: 'Forespørsler', value: '${stats.offersTotal}'),
              FactRow(
                label: SubstituteTexts.saidYes,
                value: yesShareText(stats) ?? SubstituteTexts.noneYet,
              ),
              FactRow(
                label: 'Oppdrag i alt',
                value: '${stats.assignmentsTotal}',
              ),
              FactRow(
                label: SubstituteTexts.assignmentsLast30,
                value: '${stats.assignmentsLast30Days}',
              ),
              FactRow(label: 'Oppmøte', value: _share(stats.attendanceRate)),
              FactRow(
                label: 'Sene avbestillinger',
                value: _share(stats.lateCancellationRate),
              ),
              FactRow(
                label: 'Vurdering fra skolen',
                value:
                    stats.schoolRating == null
                        ? SubstituteTexts.noneYet
                        : stats.schoolRating!.toStringAsFixed(1),
              ),
              if (knownClasses(stats).isNotEmpty)
                FactRow(
                  label: SubstituteTexts.knownClasses,
                  value: knownClasses(stats).join(', '),
                ),
            ],
          ],
        ),
        _ListCard(
          label: SubstituteTexts.sectionOffers,
          lines: [
            for (final offer in data.offers)
              _Line(
                title: myShiftWhen(offer.shift),
                detail:
                    '${myShiftTitle(offer.shift)} · '
                    '${SubstituteTexts.offerStatusText(offer.status)}',
              ),
          ],
        ),
        _ListCard(
          label: SubstituteTexts.sectionAssignments,
          lines: [
            for (final a in data.assignments)
              _Line(
                title: myShiftWhen(a.shift),
                detail: [
                  myShiftTitle(a.shift),
                  if (a.cancelledAt != null) 'Avlyst',
                  if (a.attended == true) 'Møtte',
                  if (a.attended == false) 'Møtte ikke',
                ].join(' · '),
              ),
          ],
        ),
        _ListCard(
          label: SubstituteTexts.sectionPeriods,
          lines: [
            for (final period in data.availability)
              _Line(
                title: periodText(period.startsAt, period.endsAt),
                detail:
                    period.source == AvailabilitySource.admin
                        ? SubstituteTexts.setBySchool
                        : null,
              ),
          ],
        ),
        _ListCard(
          label: SubstituteTexts.sectionMessages,
          lines: [
            for (final m in data.messages)
              _Line(
                title:
                    '${shortDateText(localDateOf(m.createdAt))} '
                    '${clockText(m.createdAt)} · ${m.channel.value.toUpperCase()}',
                detail: [if (m.title case final t?) t, m.body].join(': '),
              ),
          ],
        ),
        _ListCard(
          label: SubstituteTexts.sectionNotAsked,
          lines: [
            for (final n in data.notAsked)
              _Line(title: myShiftWhen(n.shift), detail: n.why),
          ],
        ),
      ],
    );
  }
}

class _ListCard extends StatelessWidget {
  const _ListCard({required this.label, required this.lines});

  final String label;
  final List<Widget> lines;

  @override
  Widget build(BuildContext context) {
    return InfoCard(
      label: label,
      children:
          lines.isEmpty
              ? [
                Text(
                  SubstituteTexts.noneYet,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ]
              : lines,
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.title, required this.detail});

  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final detail = this.detail;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: text.bodyLarge),
          if (detail != null && detail.isNotEmpty)
            Text(
              detail,
              style: text.bodyMedium?.copyWith(color: InnhoppColors.inkMuted),
            ),
        ],
      ),
    );
  }
}
