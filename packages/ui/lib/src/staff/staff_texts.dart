import 'package:domain/domain.dart';

import '../substitute/formatting.dart';

/// Every text in the staff app (step 10B), from MeldFravaer.html and
/// Kvittering.html. No reason for an absence is ever asked for or shown
/// (rule 11).
abstract final class StaffTexts {
  // Startsiden.
  static const homeTitle = 'Mine fravær';
  static String hello(String name) => 'Hei, ${name.split(' ').first}';
  static const report = 'Meld fravær';
  static const nothingReported = 'Du har ikke meldt fravær.';
  static const recent = 'Siste 14 dager';
  static const signOut = 'Logg ut';
  static const menu = 'Meny';
  static const loadFailed = 'Fikk ikke hentet fraværet ditt. Sjekk nettet.';
  static const retry = 'Prøv igjen';
  static String coveredCount(int covered, int total) =>
      total == 0
          ? 'Ingen timer trenger vikar'
          : '$covered av $total ${total == 1 ? 'time' : 'timer'} dekket';
  static const withdrawnLabel = 'Trukket';

  // Meld fravær.
  static const when = 'Når';
  static const today = 'I dag';
  static const tomorrow = 'I morgen';
  static const pickDate = 'Velg dato';
  static const wholeDay = 'Hele dagen';
  static const partOfDay = 'Deler av dagen';
  static const severalDays = 'Flere dager';
  static String untilAndIncluding(String date) => 'Til og med $date';
  static const pickLastDay = 'Velg siste dag';
  static const yourLessons = 'Timene dine denne dagen';
  static const noLessons = 'Du har ingen timer denne dagen.';
  static const tapLessons = 'Trykk på timene du er borte fra.';
  static const noteLabel = 'Beskjed til vikaren (valgfritt)';
  static const noteHint = 'For eksempel hvor opplegget ligger.';
  static const noteWarning =
      'Ikke skriv hvorfor du er borte. Det deles aldri med vikaren.';
  static String reportButton({required int lessons, required int days}) {
    if (days > 1) return 'Meld fravær for $days dager';
    if (lessons == 0) return 'Meld fravær';
    return 'Meld fravær for $lessons ${lessons == 1 ? 'time' : 'timer'}';
  }

  static const sending = 'Sender …';
  static String refusal(AbsenceRefusal refusal) => switch (refusal) {
    AbsenceRefusal.endsBeforeStart => 'Slutten må være etter starten.',
    AbsenceRefusal.inThePast => 'Den tiden er allerede over.',
    AbsenceRefusal.tooLong => 'Over 14 dager meldes til skolen, ikke i appen.',
    AbsenceRefusal.noteSensitive =>
      'Beskjeden ser ut til å si hvorfor du er borte, eller har navnet ditt. '
          'Skriv den om, så vikaren bare får det praktiske.',
  };
  static const sendFailed =
      'Fravær ble ikke meldt. Sjekk nettet og prøv igjen.';

  // Kvittering.
  static const receiptLabel = 'Fravær meldt';
  static const receiptTitle = 'Fraværet er meldt';
  static String firstDispatch(DateTime at, DateTime now) {
    if (!at.isAfter(now.add(const Duration(minutes: 1)))) {
      return 'Du trenger ikke gjøre noe mer. Forespørsler til vikarer går '
          'ut nå.';
    }
    final today = localDateOf(now);
    final day = localDateOf(at);
    final when =
        day == today
            ? 'i dag'
            : day == addDays(today, 1)
            ? 'i morgen'
            : longDateText(day).toLowerCase();
    return 'Du trenger ikke gjøre noe mer. Første forespørsel til vikarer går '
        'ut kl. ${clockText(at)} $when.';
  }

  static const nothingToCover =
      'Du har ingen timer i perioden, så skolen trenger ikke vikar.';
  static const willNotify =
      'Du får en melding når timene er dekket. Skolen ser status fortløpende.';
  static const done = 'Ferdig';
  static const withdraw = 'Jeg er frisk likevel, trekk meldingen';
  static const withdrawTitle = 'Trekke fraværet?';
  static const withdrawBody =
      'Vikarer som er spurt, får beskjed om at de ikke trengs.';
  static const cancel = 'Avbryt';
  static const confirmWithdraw = 'Trekk meldingen';
  static const withdrawnTitle = 'Fraværet er trukket';
  static const withdrawnBody = 'Velkommen tilbake!';
  static const substituteAlreadyHas =
      'En vikar hadde allerede tatt noen av timene. Skolen gir beskjed.';
  static const withdrawFailed =
      'Fikk ikke trukket fraværet. Sjekk nettet og prøv igjen.';
  static const absenceTitle = 'Fravær';
  static const notFound = 'Fant ikke fraværet.';

  static String coverLabel(CoverStatus status) => switch (status) {
    CoverStatus.covered => 'Dekket',
    CoverStatus.waiting => 'Venter',
    CoverStatus.withdrawn => 'Trukket',
  };

  /// "5B · Matematikk", or the role for a duty without a class.
  static String lessonText(Lesson lesson, Role role) {
    final parts = [
      if (lesson.className case final name?) name,
      if (lesson.subject case final subject?) subjectText(subject),
    ];
    return parts.isEmpty ? jobRoleText(role) : parts.join(' · ');
  }

  /// The same for a timetable entry.
  static String entryText(TimetableEntry entry) {
    final parts = [
      if (entry.className case final name?) name,
      if (entry.subject case final subject?) subjectText(subject),
    ];
    return parts.isEmpty ? jobRoleText(entry.role) : parts.join(' · ');
  }
}
