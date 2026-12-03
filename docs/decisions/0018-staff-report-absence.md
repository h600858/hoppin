---
status: godkjent
dato: 2026-12-03
---

# 0018. Lærerappen, backend: fravær meldes med en callable

## Kontekst

Steg 10 er lærerappen: meld fravær med dato, tidsrom og beskjed til vikaren, og få en
kvittering som forklarer hva som skjer videre (MeldFravaer.html og Kvittering.html).
Til nå skrev appen fraværet rett i Firestore, og reglene sjekket feltene. Kvitteringen
trenger mer enn reglene kan gi: når første forespørsel går ut (stilletiden ligger i
`schoolConfigs`, som ansatte ikke får lese) og hvilke timer som dekkes. Eirik valgte å
dele steget i 10A (backend) og 10B (appen), og skrev selv `planAbsenceReport` og
`isNewlyCovered`.

## Beslutning

**`reportAbsence` er en callable.** Serveren leser den ansatte, skolen og
konfigurasjonen, regner ut perioden med `planAbsenceReport`, oppretter fraværet, bygger
oppdragene med en gang og svarer med oppdragene og `firstDispatchAt`. Triggeren
`onAbsenceCreated` kjører fortsatt, finner oppdragene og gjør ingenting. Appen får ikke
lenger skrive i `absences`.

**Perioden i skolens lokale tid.** `date` og `lastDate` er første og siste dag, `from`
er start første dag og `to` er slutt siste dag. Null betyr midnatt og slutten av dagen.
Avslag: `ends_before_start`, `in_the_past` og `too_long` (over 14 dager, som
`MAX_ABSENCE_DAYS`). Et fravær som begynte tidligere i dag er greit: byggeren tar bare
timer som ikke er over.

**Idempotens uten callResults.** Fraværets ID lages av den ansatte og nøkkelen
(`reportedAbsenceId`). Et nytt kall med samme nøkkel finner det første fraværet og gir
samme svar. Samme nøkkel for et annet fravær avvises.

**Beskjed til vikaren.** Et nytt felt `substituteNote` (maks 300 tegn) på fraværet,
kopiert til oppdragene når de bygges. Vikaren ser den i appen (10B). Den går aldri i SMS
eller push: vakten for regel 11 har den nå som en frase den stopper, sammen med
`comment`. Beskjeden sjekkes med den samme vakten når fraværet meldes: nevner den navnet
eller et ord som sier noe om hvorfor (syk, lege, permisjon og så videre), avvises den med
`note_sensitive`. `comment` er bare for skolen, og appen sender den ikke.

**Én push når alt er dekket.** Triggeren `onShiftWritten` spør `isNewlyCovered` om
endringen gjorde alle oppdragene til fraværet dekket. Dekket er `confirmed`,
`completed` og `manually_assigned`, ikke `claimed`, siden et ja kan angres i to
minutter. Trukne og avlyste oppdrag telles ikke. Pushen «Alle timene dine tor 19.11 har
vikar.» går én gang per fravær (meldings-ID `{absenceId}_covered_push`), uten navn,
aldri på SMS, ikke i stilletiden og ikke når utsending er slått av.

## Konsekvenser

- Ny meldingstype `covered` i `messages`, til ansatte.
- `shifts` og `absences` har et nytt påkrevd felt. Data i emulatoren må seedes på nytt.
- Den ansatte kan liste egne fravær og oppdragene til ett fravær. Reglene for det finnes
  fra før, og nye regeltester sier at spørringene skal gå.
- Blir alt dekket i stilletiden, kommer ingen push. Appen viser statusen.
