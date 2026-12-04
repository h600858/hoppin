---
status: godkjent
dato: 2026-12-04
---

# 0021. Admin web: dagens oversikt, eskalering og manuell tildeling

## Kontekst

Steg 11B er den første delen av admin web med skjermer: skallet, dagens oversikt,
eskaleringsskjermen og manuell tildeling (AdminOversikt.html og AdminEskalering.html).
Backend fikk de siste kallene i 11A (decisions/0020). Eirik valgte svarene under før
koden ble skrevet, og skrev selv `overviewCounts`.

## Beslutning

**Tildel manuelt når som helst (1a).** Planen sier at administratoren skal kunne
overstyre hele veien (plan 4.1), og skissen har «Tildel manuelt» på oppdrag som er sendt
ut. `assignManually` tar nå oppdrag som venter, er sendt ut, er eskalert eller er løst
internt. Statusmaskinen har tre nye overganger til `manually_assigned`: fra `pending`,
`offering` og `unfilled`. Åpne tilbud lukkes i samme transaksjon uten melding: sendte
blir `superseded`, som når en annen tar det, og køede blir `withdrawn`. Et oppdrag i
angrefristen (`claimed`) avvises med `claimed`, fordi en vikar holder på å ta det. Avslaget
`not_escalated` heter nå `not_open`: dekket, trukket eller avlyst.

**Hvem man velger (2a).** Fra tabellen søker admin i vikarene på skolen og velger én.
Serveren sjekker de harde filtrene som før og svarer med det som stoppet det, på norsk i
dialogen. Den rangerte listen med begrunnelser finnes på eskaleringsskjermen.

**Hvem som er spurt, uten kanal (3a).** Pakken lagrer ikke om det gikk på push eller
SMS, og admin kan ikke lese meldingene. Skjermen viser bølge, tidspunkt og svar.

**Nytt behov med klokkeslett (4a).** Admin velger ansatt, dag og hele dagen, fra og til,
eller flere dager. Serveren finner timene fra timeplanen som for appen.

**Navnet på den som er borte vises (5a).** «Eva Fjeld · meldt 06:52». Admin kan lese
fraværet, og regel 11 gjelder det som går ut, ikke det skolen ser.

**Bygget for PC (6).** Sidemeny fra 1024 piksler, skuff under det. Ingen egen mobilvisning.

**Ingen lyd eller popup (7).** Tallet i menyen og raden i tabellen oppdateres live.

**Live fra Firestore.** Oversikten lytter på skolen, konfigurasjonen, dagens oppdrag,
åpne eskaleringer og oppgaver, ansatte og vikarer, og for hvert oppdrag på tilbudene,
hendelsene og fraværet. Hver spørring nevner skolen, så reglene kan bevise hva den gir
(regeltestene «the lists admin web reads»). Aktivitetsfeltet bygges av hendelsene og av
nei fra tilbudene, nyeste først, de femten siste.

**De fire tallene (`overviewCounts`).** Oppdrag i dag er alle unntatt trukket og
avlyst. Dekket automatisk er bekreftet og fullført. Sendt ut er til utsending og i
angrefristen. Trenger deg er eskalert. Manuelt tildelt teller i dag, men ikke som
automatisk.

**Pause all utsending** bruker `updateSchoolConfig` med de seks bryterne som de er, og
nødbryteren snudd. Begrunnelsen kreves og havner i versjonsloggen.

## Konsekvenser

- Fire nye sammensatte indekser: `shifts` (schoolId, date), `offers` (schoolId,
  shiftId), `adminTasks` (schoolId, status) og `substitutes` (tenantId, schoolIds).
- En admin på flere skoler ser den første i `schoolIds` (open-questions 38).
- Vikarer og Regler i menyen kommer i 11C. Timeplan og Beslutningslogg vises ikke før de
  finnes.
