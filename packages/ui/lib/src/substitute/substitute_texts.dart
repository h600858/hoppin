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

  // Placeholders until step 9B2.
  static const comingShifts = 'Oppdragene dine kommer her.';
  static const comingProfile = 'Profilen din kommer her.';
  static const signOut = 'Logg ut';

  // Notifications.
  static const pushYes = 'Ja, jeg tar den';
  static const pushNo = 'Kan ikke';
  static const pushChannelName = 'Forespørsler om vikaroppdrag';
  static const pushChannelDescription =
      'Når en skole spør om du kan ta et oppdrag.';
}
