---
status: godkjent
dato: 2026-12-03
---

# 0020. Admin web, backend: regler, nytt behov, vikarregister og innboks

## Kontekst

Steg 11 er admin web i minimumsversjon: dagens oversikt, manuell tildeling,
vikarregisteret og av og på per filter (plan 13.3, uke 11). Eskaleringen har hatt sine
tre handlinger siden steg 8B (decisions/0014). Det som manglet i backend var å endre
reglene, å melde fravær for en ansatt, å vedlikeholde registeret og å lukke oppgaver i
innboksen. Eirik valgte å dele steget i 11A (backend), 11B (oversikt og eskalering) og
11C (vikarregister og regler), og skrev selv `planConfigChange`.

## Beslutning

**Seks nye callables, bare for administrator på skolen.** Noe som ikke finnes, får
samme avslag som noe på en annen skole, så admin web ikke kan brukes til å se seg rundt.

**`updateSchoolConfig`: av og på, med begrunnelse.** Forespørselen har hele ønsket
tilstand for seks brytere: nødbryteren `dispatchEnabled` og filtrene `roleMatch`,
`timeCollision`, `classBlocks`, `workingTimeLimits` og `alreadyAsked`. Politiattest er
ikke en bryter, så den kan ikke slås av selv ved en feil (regel 10). Hver endring krever
en begrunnelse (plan 9.3). `expectedVersion` stopper to administratorer som lagrer
samtidig (`stale_version`). Konfigurasjonen får ny versjon, og den samme lagres i
`schoolConfigs/{skole}/versions/{versjon}` med hvem, når, hvorfor og hva som endret
seg. Det er revisjonsloggen, og den er også konfigurasjonen beslutningene i matchingen
viser til med `configVersion` (regel 8). Vekter, frister og bølger kommer senere.

**`createAbsence`: nytt behov for en ansatt.** Samme vei som `reportAbsence`, med samme
avslag og samme sjekk av beskjeden til vikaren, men med `source: admin`, hvem som meldte
og en kommentar bare for skolen. Fravær uten person (ledig stilling) og oppdrag lagt inn
for hånd venter (decisions/0010 sier admin skal kunne det).

**Vikarregisteret.**
- `upsertSubstitute` legger til eller endrer navn, telefon, e‑post, roller,
  kvalifikasjoner med politiattest og sperrede klasser. Preferansene er vikarens egne,
  innloggingen kobles ved første pålogging, og status har sin egen callable. En ny vikar
  får standardpreferanser (alle ukedager, 07:30 til 16:00, push og SMS) til hun endrer
  dem selv. Et nummer som en annen vikar eller ansatt har, avvises (`phone_taken`),
  fordi to personer på ett nummer ikke kan logge inn (decisions/0011).
- `setSubstituteStatus` setter `active` eller `paused`. En vikar som har sluttet, kan
  ikke tas tilbake herfra. Sluttet settes ikke fra admin web: det handler om sletting og
  hører til personvernrutinene i steg 12.
- `substituteFigures` gir to tall per vikar: oppdrag siste 30 dager og hvor ofte hun sier
  ja (`acceptRate`, null under fem forespørsler, vist som «Ny»). Statistikken selv er
  fortsatt bare for vikaren (3b).

**`closeAdminTask`.** Lukker en oppgave med hvem og når. Eskaleringer lukkes bare av sine
tre handlinger, så en oppgave aldri står som løst mens oppdraget mangler vikar.

**Varselet om eskalering sier hvor.** Push og SMS slutter nå med `admin.innhopp.no` i
stedet for «Innhopp». Adressen er en konstant (`ADMIN_WEB_HOST`) til domenet er bestemt
i steg 12. Ingen lenke til hver eskalering: SMS‑en må holde seg i én melding, og
eskaleringen ligger øverst i oversikten.

## Konsekvenser

- Ny modell `ConfigVersion` (schema, fixtur og regeltest). Seeden skriver ingen
  versjon 1; loggen begynner med første endring.
- `reportAbsence` tar hvem som melder. Fraværets ID lages av den som melder og nøkkelen,
  som før for ansatte.
- En pauset vikar spørres ikke, men tilbud hun alt har fått, står til fristen.
- Bytter admin nummeret til en vikar som har logget inn, beholder hun innloggingen.
