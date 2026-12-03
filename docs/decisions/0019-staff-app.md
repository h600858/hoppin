---
status: godkjent
dato: 2026-12-03
---

# 0019. Lærerappen: mine fravær, meld fravær og kvittering

## Kontekst

Steg 10B er appen til de ansatte, bygget på callablen fra 10A (decisions/0018). Den
ansatte skal kunne melde fravær på under ett minutt, se at timene blir dekket, og trekke
meldingen hvis hun blir frisk. Skissene er MeldFravaer.html og Kvittering.html. Eirik
godkjente fem valg før koden ble skrevet, og skrev selv `lessonsOn` og `coverStatusOf`.

## Beslutning

**Startsiden er «Mine fravær» på `/ansatt` (2a).** Ingen bunnmeny: å melde fravær er
det eneste de ansatte gjør i appen. Siden viser fravær som ikke er over, med «2 av 3
timer dekket», og fravær fra de siste 14 dagene under «Siste 14 dager». Logg ut ligger i
menyen oppe til høyre.

**Deler av dagen velges ved å trykke på timene (1a).** Perioden går fra starten av den
første timen hun trykker på til slutten av den siste, og timene imellom er med. Appen
sender `from` og `to` fra timeplanen, så serveren får nøyaktig de timene hun så. Hele
dagen og flere dager sender ingen klokkeslett.

**Timene hentes fra timeplanen med `lessonsOn`.** Appen leser timeplanen én gang når
skjemaet åpnes. Finnes den ikke, kan hun likevel melde hele dagen eller flere dager.

**Trekke meldingen fra kvitteringen og fra hvert fravær (3a).** Begge spør først. Er en
time allerede dekket, sier appen at skolen gir vikaren beskjed.

**Første utsending vises bare på kvitteringen (4a).** `firstDispatchAt` kommer fra
svaret på `reportAbsence` og sendes med i adressen (`?forste=`). Åpnet senere fra
listen viser siden bare status per time.

**Status per time med `coverStatusOf`.** Dekket er `confirmed`, `completed` og
`manually_assigned`, som i `isNewlyCovered`. Trukket er `withdrawn` og `cancelled`.
Alt annet venter. Et ja som kan angres (`claimed`) vises som venter.

**Beskjeden fra læreren hos vikaren (5).** Forespørselen og kortet i Mine oppdrag viser
`substituteNote` under «Beskjed fra læreren». Bare i appen, aldri i SMS eller push.

**Push også for ansatte.** Appen registrerer enheten for den som er logget inn, vikar
eller ansatt. Et trykk på «Timene dine er dekket» åpner Mine fravær (`PushTarget`).

## Konsekvenser

- `MobileApp` tar `StaffData` og `StaffActions`. Den midlertidige innlogget-siden brukes
  ikke lenger i mobilappen.
- `PushTap` har et mål. Gamle tester som bare bruker `offerId`, virker som før.
- Er appen åpen når alt blir dekket, vises ingen push. Statusen på skjermen endres med
  en gang.
- Den ansatte bruker den første skolen i `schoolIds`. Ansatte på flere skoler er ikke
  støttet ennå.
