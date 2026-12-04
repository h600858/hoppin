import 'package:domain/domain.dart';

import '../substitute/formatting.dart';

/// Every text in admin web (step 11B), from AdminOversikt.html and
/// AdminEskalering.html. Admin may see who is away (decisions/0021, 5a):
/// rule 11 is about what goes out, not what the school sees.
abstract final class AdminTexts {
  static const appName = 'Innhopp';
  static const adminRole = 'Administrator';
  static const signOut = 'Logg ut';
  static const menu = 'Meny';
  static const loadFailed = 'Fikk ikke hentet dagen. Sjekk nettet.';
  static const retry = 'Prøv igjen';
  static const actionFailed = 'Det gikk ikke. Sjekk nettet og prøv igjen.';

  // Menyen.
  static const navToday = 'I dag';
  static const navEscalations = 'Eskaleringer';

  // Dagens oversikt.
  static String live(DateTime? lastChange) =>
      lastChange == null
          ? 'Oppdateres live'
          : 'Oppdateres live · sist endret ${clockText(lastChange)}';
  static const previousDay = 'Forrige dag';
  static const nextDay = 'Neste dag';
  static const todayButton = 'I dag';
  static const pause = 'Pause all utsending';
  static const resume = 'Slå på utsending';
  static const paused =
      'Utsending er satt på pause. Ingen forespørsler eller bekreftelser går ut.';
  static const newNeed = 'Nytt behov';
  static const countToday = 'Oppdrag i dag';
  static const countCovered = 'Dekket automatisk';
  static const countSentOut = 'Sendt ut nå';
  static const countNeedsYou = 'Trenger deg';
  static const seeEscalation = 'Se eskalering';
  static const shifts = 'Oppdrag';
  static const filterAll = 'Alle';
  static const filterOpen = 'Åpne';
  static const filterCovered = 'Dekket';
  static const columnTime = 'Tid';
  static const columnWhat = 'Klasse og fag';
  static const columnStatus = 'Status';
  static const columnWho = 'Vikar / utsending';
  static const noShifts = 'Ingen oppdrag denne dagen.';
  static const noShiftsFiltered = 'Ingen oppdrag her.';
  static const solveNow = 'Løs nå';
  static const assign = 'Tildel manuelt';
  static const activity = 'Aktivitet';
  static const activityLive = 'Live';
  static const noActivity = 'Ingenting har skjedd ennå.';
  static const inbox = 'Innboks';
  static const closeTask = 'Lukk';

  /// The second line under the class: who is away and when it was reported.
  static String reported({
    required String? awayName,
    required DateTime? reportedAt,
    required AbsenceSource? source,
    required LocalDate day,
  }) {
    final parts = <String>[];
    if (awayName != null) parts.add(awayName);
    if (reportedAt != null) {
      final reportedDay = localDateOf(reportedAt);
      final when =
          reportedDay == day
              ? clockText(reportedAt)
              : reportedDay == addDays(day, -1)
              ? 'i går ${clockText(reportedAt)}'
              : '${shortDateText(reportedDay).toLowerCase()} ${clockText(reportedAt)}';
      parts.add(
        source == AbsenceSource.admin ? 'meldt av skolen $when' : 'meldt $when',
      );
    }
    return parts.join(' · ');
  }

  static String statusLabel(ShiftStatus status) => switch (status) {
    ShiftStatus.pending => 'Venter',
    ShiftStatus.offering => 'Sendt ut',
    ShiftStatus.claimed => 'Angrefrist',
    ShiftStatus.confirmed || ShiftStatus.completed => 'Dekket',
    ShiftStatus.manuallyAssigned => 'Tildelt',
    ShiftStatus.escalated => 'Eskalert',
    ShiftStatus.unfilled => 'Løst internt',
    ShiftStatus.withdrawn => 'Trukket',
    ShiftStatus.cancelled => 'Avlyst',
  };

  /// What the «Vikar / utsending» column says.
  static String detail({
    required Shift shift,
    required String? substituteName,
    required int wave,
    required int asked,
    required DateTime now,
  }) {
    final who = substituteName ?? 'Ukjent vikar';
    final assignedAt = shift.assignedAt;
    switch (shift.status) {
      case ShiftStatus.pending:
        return 'Ikke sendt ut ennå';
      case ShiftStatus.offering:
        final deadline = shift.deadlineAt;
        final parts = [
          if (wave > 0) 'Bølge $wave',
          '$asked spurt',
          if (deadline != null)
            deadline.isAfter(now)
                ? 'svar innen ${durationText(deadline.difference(now))}'
                : 'fristen er ute',
        ];
        return parts.join(' · ');
      case ShiftStatus.claimed:
        return '$who sa ja, kan angre ennå';
      case ShiftStatus.confirmed || ShiftStatus.completed:
        return assignedAt == null
            ? who
            : '$who · bekreftet ${clockText(assignedAt)}';
      case ShiftStatus.manuallyAssigned:
        return assignedAt == null
            ? '$who · tildelt'
            : '$who · tildelt ${clockText(assignedAt)}';
      case ShiftStatus.escalated:
        final deadline = shift.deadlineAt;
        return deadline == null
            ? '$asked spurt, ingen ja'
            : '$asked spurt, ingen ja. Frist gikk ut ${clockText(deadline)}';
      case ShiftStatus.unfilled:
        return 'Skolen ordnet det selv';
      case ShiftStatus.withdrawn:
        return 'Fraværet ble trukket';
      case ShiftStatus.cancelled:
        return 'Trengs ikke lenger';
    }
  }

  /// One line in the activity feed. [title] is the shift, [name] whoever
  /// acted on it, when known.
  static String? eventText(ShiftEvent event, String title, String? name) {
    final who = name ?? 'En vikar';
    return switch (event.to) {
      ShiftStatus.pending => 'Nytt oppdrag fra timeplanen: $title',
      ShiftStatus.offering =>
        event.from == ShiftStatus.escalated
            ? 'Ny bølge sendt for $title'
            : event.from == ShiftStatus.claimed
            ? '$who angret ja til $title'
            : 'Sendt ut: $title',
      ShiftStatus.claimed => '$who takket ja til $title',
      ShiftStatus.confirmed => '$who har $title',
      ShiftStatus.completed => null,
      ShiftStatus.escalated =>
        '$title eskalert til deg. Ingen svarte ja innen fristen',
      ShiftStatus.manuallyAssigned => '$who tildelt $title',
      ShiftStatus.unfilled => '$title løst internt',
      ShiftStatus.withdrawn => '$title trukket, fraværet er borte',
      ShiftStatus.cancelled => '$title trengs ikke lenger',
    };
  }

  static String declined(String title, String? name) =>
      '${name ?? 'En vikar'} takket nei til $title';

  /// A task in the inbox. Escalations have their own screen.
  static String task(AdminTask task, String? substituteName) => switch (task
      .kind) {
    AdminTaskKind.longAbsence =>
      'Et fravær er over 14 dager. Ingen oppdrag er laget, så skolen må '
          'ordne vikar selv.',
    AdminTaskKind.withdrawnWithAssignment =>
      'Et fravær ble trukket, men ${substituteName ?? 'en vikar'} hadde '
          'allerede oppdraget. Gi beskjed om at hun ikke trengs.',
    AdminTaskKind.ambiguousLogin =>
      'Et telefonnummer hører til flere personer, så innloggingen ble '
          'ikke koblet. Rett nummeret i registeret.',
    AdminTaskKind.smsCapReached =>
      'Taket for SMS i dag er nådd. Flere SMS går ikke ut før i morgen.',
    AdminTaskKind.messageBlocked =>
      'En melding ble stoppet fordi den kunne avsløre noe sensitivt. '
          'Den ble ikke sendt.',
    AdminTaskKind.deliveryFailures =>
      'SMS kommer ikke fram til ${substituteName ?? 'en vikar'}. Sjekk '
          'nummeret.',
    AdminTaskKind.escalation => 'Et oppdrag er eskalert.',
  };

  // Pause.
  static const pauseTitle = 'Pause all utsending?';
  static const pauseBody =
      'Ingen forespørsler, påminnelser eller bekreftelser går ut før du slår '
      'det på igjen. Oppdrag som er sendt ut, kan fortsatt besvares.';
  static const resumeTitle = 'Slå på utsending igjen?';
  static const resumeBody =
      'Det som har ventet, går ut ved neste runde, innen ett minutt.';
  static const reasonLabel = 'Hvorfor (lagres i loggen)';
  static const cancel = 'Avbryt';
  static const confirmPause = 'Pause utsending';
  static const confirmResume = 'Slå på';
  static String configRefusal(ConfigRefusal refusal) => switch (refusal) {
    ConfigRefusal.reasonMissing => 'Skriv en begrunnelse.',
    ConfigRefusal.noChange => 'Det er allerede slik.',
    ConfigRefusal.staleVersion =>
      'Noen andre endret reglene akkurat nå. Lukk og prøv igjen.',
  };

  // Tildel manuelt.
  static const assignTitle = 'Tildel manuelt';
  static const assignBody =
      'Velg en vikar du har snakket med. Hun får beskjed på push eller SMS. '
      'Forespørsler som er ute, lukkes.';
  static const searchSubstitute = 'Søk etter vikar';
  static const noSubstitutes = 'Ingen vikarer passer søket.';
  static const assignButton = 'Tildel';
  static String assigned(String name) => '$name har fått oppdraget.';
  static String confirmAssign(String name) => 'Tildele oppdraget til $name?';
  static const confirmAssignBody =
      'Hun får beskjed på push eller SMS med en gang.';
  static String assignmentRefusal(ManualAssignmentRefusal refusal) =>
      switch (refusal) {
        ManualAssignmentRefusal.notOpen =>
          'Oppdraget er ikke åpent lenger. Det er dekket eller trukket.',
        ManualAssignmentRefusal.claimed =>
          'En vikar holder på å ta oppdraget akkurat nå. Vent to minutter.',
        ManualAssignmentRefusal.ended => 'Oppdraget er over.',
        ManualAssignmentRefusal.notInPool =>
          'Vikaren er ikke registrert på skolen.',
        ManualAssignmentRefusal.policeCertificate =>
          'Vikaren har ikke gyldig politiattest den dagen. Det kan ikke '
              'overstyres.',
        ManualAssignmentRefusal.inactive => 'Vikaren er satt på pause.',
        ManualAssignmentRefusal.role =>
          'Vikaren er ikke registrert for denne rollen.',
        ManualAssignmentRefusal.timeCollision =>
          'Vikaren har et annet oppdrag samtidig.',
        ManualAssignmentRefusal.classBlock =>
          'Vikaren er sperret for denne klassen.',
        ManualAssignmentRefusal.workingTimeLimit =>
          'Vikaren går over arbeidstiden sin med dette oppdraget.',
        ManualAssignmentRefusal.formalCompetence =>
          'Oppdraget krever formell kompetanse vikaren ikke har.',
      };

  // Eskaleringer.
  static const escalationsTitle = 'Eskaleringer';
  static const noEscalations = 'Ingen eskaleringer nå. Alt går av seg selv.';
  static const backToday = 'Tilbake til dagens oversikt';
  static const escalatedToYou = 'Eskalert til deg';
  static String deadlinePassed(DateTime deadline, DateTime now) {
    final ago = now.difference(deadline);
    return 'Frist gikk ut ${clockText(deadline)} · '
        '${ago.inMinutes < 1 ? 'nå nettopp' : '${durationText(ago)} siden'}';
  }

  static String shiftWhen(Shift shift, String roleText) =>
      '${_capitalise(longDateText(shift.date))}, '
      '${timeRangeText(shift.startsAt, shift.endsAt)} · $roleText';
  static const resolvedInternally = 'Løst internt';
  static const newWave = 'Send bredere bølge';
  static const newWaveSent =
      'Ny bølge er på vei ut, til dobbelt så mange som sist.';
  static const notEscalatedAnymore =
      'Oppdraget er ikke eskalert lenger. Noen har løst det.';
  static const candidates = 'Beste gjenstående kandidater';
  static const candidatesHint =
      'Rangert etter skolens vekter. Ingen av disse er spurt på dette oppdraget.';
  static const noCandidates =
      'Ingen flere kandidater. Ring rundt, eller løs det internt.';
  static const alternatives = 'Andre løsninger systemet fant';
  static const internalFree = 'Intern ressurs ledig';
  static String alternative(String name, InternalAlternative alternative) =>
      alternative.allLessons
          ? '$name har ingen undervisning i hele tidsrommet.'
          : '$name er ledig i ${alternative.freeLessons} av timene.';
  static const asked = 'Hvem er spurt';
  static String askedSummary(int waves, int people) =>
      '$waves ${waves == 1 ? 'bølge' : 'bølger'} · $people '
      '${people == 1 ? 'person' : 'personer'}';
  static String waveHeading(int wave, DateTime sentAt) =>
      'Bølge $wave · ${clockText(sentAt)}';
  static String answer(EscalationAnswer answer) => switch (answer) {
    EscalationAnswer.declined => 'Nei',
    EscalationAnswer.undone => 'Angret',
    EscalationAnswer.noAnswer => 'Ingen svar',
  };
  static const solveTitle = 'Hvordan ble det løst?';
  static String solution(InternalSolution solution) => switch (solution) {
    InternalSolution.internalStaff => 'En ansatt tok timene',
    InternalSolution.mergedGroups => 'Vi slo sammen grupper',
    InternalSolution.otherInternal => 'Løst på en annen måte',
  };
  static const resolved = 'Eskaleringen er løst.';
  static String resolution(EscalationResolution resolution) =>
      switch (resolution) {
        EscalationResolution.manualAssignment => 'Tildelt manuelt.',
        EscalationResolution.newWave => 'Ny bølge sendt.',
        EscalationResolution.internalStaff => 'En ansatt tok timene.',
        EscalationResolution.mergedGroups => 'Grupper ble slått sammen.',
        EscalationResolution.otherInternal => 'Løst internt.',
        EscalationResolution.withdrawn => 'Fraværet ble trukket.',
      };
  static const notFound = 'Fant ikke eskaleringen.';
  static const unknownPerson = 'Ukjent';

  // Nytt behov.
  static const needTitle = 'Nytt behov';
  static const needWho = 'Hvem er borte';
  static const pickStaff = 'Velg ansatt';
  static const needDay = 'Dag';
  static const wholeDay = 'Hele dagen';
  static const hours = 'Klokkeslett';
  static const severalDays = 'Flere dager';
  static const from = 'Fra';
  static const to = 'Til';
  static const lastDay = 'Til og med';
  static const pickDay = 'Velg dag';
  static const noteLabel = 'Beskjed til vikaren (valgfritt)';
  static const noteHint = 'For eksempel hvor opplegget ligger.';
  static const noteWarning =
      'Aldri hvorfor hun er borte. Beskjeden vises for vikaren.';
  static const commentLabel = 'Kommentar for skolen (valgfritt)';
  static const commentHint = 'Vises bare her, aldri for vikarer.';
  static const createNeed = 'Opprett behov';
  static const sending = 'Sender …';
  static String needCreated(int shifts) =>
      shifts == 0
          ? 'Fraværet er registrert. Det trengs ingen vikar etter timeplanen.'
          : 'Fraværet er registrert, med $shifts '
              '${shifts == 1 ? 'oppdrag' : 'oppdrag'} fra timeplanen.';
  static String absenceRefusal(AbsenceRefusal refusal) => switch (refusal) {
    AbsenceRefusal.endsBeforeStart => 'Slutten må være etter starten.',
    AbsenceRefusal.inThePast => 'Den tiden er allerede over.',
    AbsenceRefusal.tooLong =>
      'Over 14 dager kan ikke meldes her ennå. Meld det i perioder.',
    AbsenceRefusal.noteSensitive =>
      'Beskjeden ser ut til å si hvorfor hun er borte, eller har navnet '
          'hennes. Skriv den om.',
  };

  static String _capitalise(String text) =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
}
