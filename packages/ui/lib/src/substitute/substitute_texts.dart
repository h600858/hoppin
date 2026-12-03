import 'package:domain/domain.dart';

import 'formatting.dart';

// Every text the substitute screens show, in one place, so tests and screens
// agree (as auth_texts.dart for the login).

abstract final class SubstituteTexts {
  static const navDay = 'Dagen';
  static const navShifts = 'Mine oppdrag';
  static const navProfile = 'Profil';

  static const dayTitle = 'Dagen min';
  static const nothingThisDay = 'Ingenting denne dagen.';
  static const nothingHint =
      'Du får beskjed på telefonen når en skole trenger deg.';
  static const loadFailed = 'Fikk ikke hentet oppdragene. Sjekk nettet.';
  static const retry = 'Prøv igjen';

  static String openBanner(int count, Duration left) {
    final what = count == 1 ? 'ett åpent tilbud' : '$count åpne tilbud';
    return 'Du har $what. Svar innen ${durationText(left)}.';
  }

  static const openBannerAction = 'Se tilbud';

  static String kindLabel(DayItemKind kind) => switch (kind) {
    DayItemKind.open => 'Ledig nå',
    DayItemKind.mine => 'Ditt',
    DayItemKind.taken => 'Tatt av en annen',
    DayItemKind.declined => 'Du sa nei',
    DayItemKind.closed => 'Utløpt',
  };

  // The offer.
  static const offerTitle = 'Forespørsel';
  static const canYou = 'Kan du ta dette oppdraget?';
  static const noteFromTeacher = 'Beskjed fra læreren';
  static const goodToKnow = 'Godt å vite';
  static String answerWithin(Duration left) =>
      'Svar innen ${durationText(left)}. Først til mølla.';
  static const yes = 'Ja, jeg tar den';
  static const no = 'Kan ikke denne gangen';
  static const noWholeDay = 'Jeg er utilgjengelig hele dagen';
  static const sending = 'Sender svaret ditt …';
  static const yours = 'Oppdraget er ditt';
  static String undoWithin(Duration left) =>
      'Ombestemt deg? Du kan angre i ${durationText(left)} til.';
  static const undo = 'Angre';
  static const seeYou = 'Takk! Skolen har fått beskjed.';
  static const declined = 'Takk for svar';
  static const declinedBody = 'Du får beskjed neste gang det trengs vikar.';
  static const undone = 'Du har angret';
  static const undoneBody = 'Oppdraget går videre til andre vikarer.';
  static const taken = 'En annen vikar rakk det først';
  static const takenBody = 'Takk likevel! Du får beskjed neste gang.';
  static const closed = 'Oppdraget er ikke lenger ledig';
  static const closedBody = 'Det trengs ikke noe svar fra deg.';
  static const notFound = 'Fant ikke oppdraget';
  static const notFoundBody = 'Det kan være trukket, eller lenken er gammel.';
  static const sendFailed = 'Svaret kom ikke fram. Sjekk nettet og prøv igjen.';
  static const close = 'Lukk';

  static const signOut = 'Logg ut';

  // Mine oppdrag (step 9B2).
  static const myShiftsTitle = 'Mine oppdrag';
  static const tabUpcoming = 'Kommende';
  static const tabPast = 'Tidligere';
  static const noUpcoming = 'Ingen oppdrag ennå.';
  static const noUpcomingHint =
      'Når du sier ja til et oppdrag, kommer det her.';
  static const noPast = 'Ingen oppdrag de siste 30 dagene.';

  static String statusLabel(MyShiftStatus status) => switch (status) {
    MyShiftStatus.waiting => 'Venter på bekreftelse',
    MyShiftStatus.confirmed => 'Bekreftet',
    MyShiftStatus.done => 'Fullført',
  };

  static String thisWeek(int count) =>
      '${count == 1 ? 'Ett oppdrag' : '$count oppdrag'} denne uka';
  static String maxDays(int days) => 'Du har sagt maks $days dager i uka.';
  static const setUnavailable = 'Sett meg utilgjengelig';

  // Profil (step 9B2, sketch 04).
  static const profileTitle = 'Min profil';
  static String roleLine(List<String> schoolNames) =>
      schoolNames.isEmpty ? 'Vikar' : 'Vikar · ${schoolNames.join(', ')}';
  static String policeValid(LocalDate until) =>
      'Politiattest gyldig til ${numericDateText(until)}';
  static String policeExpired(LocalDate on) =>
      'Politiattesten gikk ut ${numericDateText(on)}';
  static const policeMissing = 'Ingen gyldig politiattest registrert';
  static const canTeach = 'Jeg kan undervise i';
  static const nothingToTeach = 'Skolen har ikke registrert fag ennå.';
  static const whenWork = 'Når jeg vil jobbe';
  static String workSummary(SubstitutePreferences p) =>
      'Maks ${p.maxDaysPerWeek} dager i uken · tidligst '
      '${localTimeText(p.earliestStart)} · senest ${localTimeText(p.latestEnd)}';
  static const edit = 'Endre';
  static const whatWeKnow = 'Dette vet systemet om meg';
  static const assignmentsLast30 = 'Oppdrag siste 30 dager';
  static const saidYes = 'Forespørsler jeg har sagt ja til';
  static const knownClasses = 'Klasser jeg kjenner godt';
  static const noHistory = 'Ingen historikk ennå.';
  static const seeAll = 'Se alt som er lagret om meg';
  static const profileFailed = 'Fikk ikke hentet profilen. Sjekk nettet.';

  // Når jeg vil jobbe (step 9B2).
  static const preferencesTitle = 'Når jeg vil jobbe';
  static const weekdaysLabel = 'Dager';
  static const earliestLabel = 'Tidligst';
  static const latestLabel = 'Senest';
  static const maxDaysLabel = 'Maks dager i uka';
  static const gradesLabel = 'Trinn jeg helst vil ha';
  static const gradesHint = 'Ingen valgt betyr at alle trinn passer.';
  static const channelLabel = 'Varsling';
  static String channelText(NotificationChannel channel) => switch (channel) {
    NotificationChannel.push => 'Push',
    NotificationChannel.sms => 'SMS',
    NotificationChannel.both => 'Begge',
  };
  static const save = 'Lagre';
  static const saving = 'Lagrer …';
  static const saved = 'Lagret.';
  static String preferencesRefusal(PreferencesRefusal refusal) =>
      switch (refusal) {
        PreferencesRefusal.earliestAfterLatest =>
          'Dagen må starte før den slutter.',
        PreferencesRefusal.noWeekdays => 'Velg minst én dag.',
      };
  static const saveFailed = 'Fikk ikke lagret. Sjekk nettet og prøv igjen.';

  // Sett meg utilgjengelig (step 9B2).
  static const unavailableTitle = 'Sett meg utilgjengelig';
  static const unavailableIntro =
      'Du blir ikke spurt i perioden. Du trenger ikke si hvorfor.';
  static const restOfToday = 'Resten av i dag';
  static const tomorrow = 'I morgen';
  static const chooseDays = 'Velg dager';
  static String declinedOffers(int count) =>
      'Vi har sagt nei for deg til '
      '${count == 1 ? 'ett åpent tilbud' : '$count åpne tilbud'}.';
  static String conflicts(int count) =>
      'Du har allerede ${count == 1 ? 'ett oppdrag' : '$count oppdrag'} i '
      'perioden. Ring skolen hvis du ikke kan ta det.';
  static const unavailableSaved = 'Du er satt som utilgjengelig.';
  static String unavailableRefusal(UnavailableRefusal refusal) =>
      switch (refusal) {
        UnavailableRefusal.endsBeforeStart =>
          'Perioden må slutte etter at den starter.',
        UnavailableRefusal.inThePast => 'Perioden er allerede over.',
        UnavailableRefusal.tooLong => 'En periode kan være opptil tre måneder.',
      };
  static const myPeriods = 'Når jeg er utilgjengelig';
  static const noPeriods = 'Ingen perioder.';
  static const remove = 'Fjern';
  static const setBySchool = 'Satt av skolen';
  static const removeFailed = 'Fikk ikke fjernet perioden. Prøv igjen.';

  // Alt som er lagret om meg (step 9B2).
  static const myDataTitle = 'Alt som er lagret om meg';
  static const myDataIntro =
      'Dette er alt Innhopp har lagret om deg. Ta kontakt med skolen hvis '
      'noe er feil.';
  static const myDataFailed = 'Fikk ikke hentet dataene. Sjekk nettet.';
  static const sectionProfile = 'Profil';
  static const sectionStats = 'Statistikk';
  static const sectionOffers = 'Forespørsler';
  static const sectionAssignments = 'Oppdrag';
  static const sectionPeriods = 'Perioder';
  static const sectionMessages = 'Meldinger';
  static const sectionNotAsked = 'Hvorfor jeg ikke ble spurt';
  static const noneYet = 'Ingenting.';
  static const blockedClasses = 'Klasser jeg ikke blir spurt til';
  static String offerStatusText(OfferStatus status) => switch (status) {
    OfferStatus.queued => 'I kø',
    OfferStatus.sent => 'Sendt',
    OfferStatus.accepted => 'Sa ja',
    OfferStatus.declined => 'Sa nei',
    OfferStatus.undone => 'Angret',
    OfferStatus.superseded => 'Tatt av en annen',
    OfferStatus.expired => 'Utløpt',
    OfferStatus.withdrawn => 'Trukket',
  };

  // Notifications.
  static const pushYes = 'Ja, jeg tar den';
  static const pushNo = 'Kan ikke';
  static const pushChannelName = 'Forespørsler om vikaroppdrag';
  static const pushChannelDescription =
      'Når en skole spør om du kan ta et oppdrag.';
}
