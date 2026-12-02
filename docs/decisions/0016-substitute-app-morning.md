---
status: godkjent
dato: 2026-12-02
---

# 0016. Vikarappen om morgenen: dagen, forespørselen og knapper i pushen

## Kontekst

Steg 9B1 gir vikaren det hun trenger klokka 06:30: se dagen (skisse 01), svare på en
forespørsel (skisse 02) og helst svare rett fra pushen. Eirik valgte 2a for pushen:
knappene åpner appen. Han var redd for at vikaren må logge inn for hvert svar.

## Beslutning

**Én rad per oppdrag.** `buildDayOverview` i `packages/domain` gjør tilbud, oppdrag og
tildelinger om til radene for én dag. Nyeste tilbud vinner, en tildeling vinner over
tilbud, og raden får en av fem merkelapper: Ledig nå, Ditt, Tatt av en annen, Du sa
nei, Utløpt. Den er ren og testet uten Flutter, og `DayCubit` bygger den på nytt for
hver endring i strømmene og hvert 30. sekund, så et tilbud lukkes på fristen uten at
noe skrives.

**Forespørselen følger Firestore, med svaret oppå.** `OfferAnswerCubit` leser tilbudet,
oppdraget og skolen som strømmer, så «En annen vikar rakk det først» vises med en
gang. Når et svar har gått gjennom, vises det med en gang, selv om strømmen ikke har
tatt det igjen ennå, så skjermen ikke blinker tilbake til knappene. Et ja bruker én
idempotensnøkkel per skjerm: trykker hun igjen etter et brudd på nettet, ser serveren
samme svar, ikke et nytt.

**Knappene i pushen åpner appen (2a).** På Android sender `fcmPush` tilbud og «tatt»
som rene datameldinger, med tittel og tekst i data. Appen viser dem selv med
`flutter_local_notifications`, med knappene «Ja, jeg tar den» og «Kan ikke». Er appen
lukket, gjør Firebase det i en egen isolat (`innhoppBackgroundMessage`). Et trykk
åpner `/vikar/tilbud/:id?svar=ja`, og forespørselen sender svaret når tilbudet er
lest. Var noen andre først, sendes ingenting, og skjermen sier hvorfor. «Tatt» får
samme varsel-ID som tilbudet og erstatter det. iOS viser varselet selv uten knapper
til steg 12. Andre pusher, som eskaleringer til ansatte, er vanlige varsler.

**Ingen ny innlogging.** Firebase Auth husker innloggingen på telefonen til hun logger
ut. Appen åpner derfor rett på forespørselen, innlogget, også fra en lukket app.

**Hvorfor ikke 2b nå.** 2b svarer i bakgrunnen uten å åpne appen. Da må Firebase
startes i en egen isolat, svaret sendes uten skjerm, og resultatet («du fikk det»
eller «noen var først») vises i et nytt varsel. Det er mer kode, og det kan bare
prøves på ekte telefoner mot et ekte Firebase-prosjekt (steg 12). 2a gir det samme
svaret med ett trykk til, og viser hva som skjedde.

**Tid på telefonen.** Klokkeslett vises i telefonens tidssone. Alle skolene ligger i
Norge, så det er det samme som skolens. Om det endrer seg, brukes `School.timeZone`.

**Norsk.** `flutter_localizations` med `nb` i mobilappen. Våre egne tekster står i
`SubstituteTexts`, uten `intl`.

**Versjon.** `flutter_local_notifications` låses til 19.x. 20 endret API-et (navngitte
parametere), og 21 krever Flutter 3.38. Pakken krever desugaring i Android-bygget.

## Konsekvenser

- Mobilappen har nå skall med Dagen, Mine oppdrag og Profil. Mine oppdrag og Profil er
  plassholdere til steg 9B2. Utlogging ligger under Profil.
- `PushService.taps` erstatter `openedOffers`. Forespørselen kaller
  `markOfferOpened` når den åpnes, så SMS-reserven stopper også når hun åpner fra
  dagen.
- Enheten registreres nå med Firebase Installation ID (`register()` og `onRegistered`,
  `idType: "fid"`) i stedet for registreringstoken. `getToken` og `onTokenRefresh` er
  utdatert i firebase_messaging 17, og `fcmPush` sendte allerede til FID-er.
- Det som krever telefon (varsler, knapper, bakgrunn, registreringen), prøves først i
  steg 12.
