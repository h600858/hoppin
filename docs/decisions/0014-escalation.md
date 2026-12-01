---
status: godkjent
dato: 2026-12-01
---

# 0014. Eskalering til et menneske

## Kontekst

Til steg 8B satte fristen bare oppdraget til `escalated`. Plan 7.7 sier at den som får
eskaleringen aldri skal få beskjeden «ingen svarte», men en ferdig beslutningspakke og
noen få trykk som løser saken. Plan 8.4 krever leveringsrapporter og flagging av
vikarer som ikke får meldingene.

## Beslutning

**Pakken lages ved fristen, i samme transaksjon som eskaleringen.** `escalateShift`
(`functions/src/services/escalation.ts`) setter oppdraget til `escalated`, lukker de
åpne tilbudene og skriver et `escalations`-dokument. ID-en er siste bølges
`decisionId`, så et oppdrag som eskaleres på nytt etter en ny bølge, får sin egen pakke.
Pakken inneholder:
- `asked`: alle som fikk tilbudet, i rekkefølge, og svaret (`declined`, `undone`,
  `no_answer`). Bygges av den rene funksjonen `buildEscalation`.
- `suggestions`: de fem beste gjenstående kandidatene fra matchemotoren, med én norsk
  setning hver fra `schoolReason`. De som er spurt, er tatt ut.
- `alternatives`: ansatte i samme rolle som underviser den dagen, men ikke i en eller
  flere av timene (`internalAlternatives`). Et hint, ikke en beslutning: timeplanen
  vet ikke om møter og inspeksjon.

**Én innboks.** Hver eskalering gir en `adminTasks`-oppgave av typen `escalation`, med
`escalationId`. Oppgaven og pakken lukkes i samme transaksjon som handlingen.

**Varsel til alle samtidig.** Tikket varsler alle i `escalationStaffIds`, eller skolens
administratorer når lista er tom: push med en gang, SMS etter
`smsFallbackDelaySeconds` hvis pushen ikke er åpnet, eller med en gang til den som ikke
har appen (`planEscalationAlerts`). Nødbryteren og stilletiden gjelder. Døgntaket for
SMS gjelder ikke, fordi eskaleringen er den ene meldingen skolen ikke må gå glipp av.

**Tre handlinger, bare for admin på skolen:**
- `assignManually`: `escalated` til `manually_assigned`, med en manuell tildeling
  (`{shiftId}_{substituteId}_manual`). Alle harde filtre gjelder unntatt «allerede
  spurt» og «åpent tilbud», fordi en telefonsamtale kan overstyre dem. Politiattesten
  sjekkes i tillegg for seg selv i `decideManualAssignment` (regel 10). Vikaren får
  en bekreftelse på push eller SMS, men ikke i stilletiden.
- `sendNewWave`: `escalated` tilbake til `offering`, med ny frist etter samme regel som
  første bølge. Bølgen er dobbelt så stor som bølgetabellen sier. De som har sagt nei,
  spørres ikke igjen. De som ikke svarte, kan spørres igjen, med et eget tilbud
  (`{shiftId}_{substituteId}_w{bølge}`), så det første tilbudet står urørt.
- `resolveEscalation`: `escalated` til `unfilled`, med kategorien (`internal_staff`,
  `merged_groups`, `other_internal`) for statistikken.

**Trukket fravær.** Et eskalert oppdrag trekkes som et åpent (`escalated` til
`withdrawn`), og eskaleringen lukkes som `withdrawn`.

**Statusmaskinen** har to nye overganger: `escalated` til `offering` og `escalated` til
`withdrawn` (utvider decisions/0007).

**Leveringsrapporter.** Webhooken `smsDeliveryReport` krever en delt hemmelighet
(`SMS_WEBHOOK_KEY`) og lar SMS-gatewayen tolke leverandørens format. Meldingen får
`delivered` eller `failed`, og en levert melding blir aldri `failed` igjen. Tre
mislykkede SMS på rad til samme vikar gir oppgaven `delivery_failures`.

## Konsekvenser

- Hele løkka er på plass i backend: fravær, bølger, utsending, svar, bekreftelse eller
  eskalering, og rektors avgjørelse. Skjermen kommer i admin-web i steg 11.
- Varselet til admin har ingen lenke før skjermen finnes.
- Den doble bølgestørrelsen ligger i inputen til kjøringen og dermed i input-hashen
  (regel 8), men ikke i `configVersion`.
- Fire nye indekser: `escalations` (schoolId, resolvedAt) og (shiftId, resolvedAt),
  `messages` (recipientId, channel, createdAt synkende) og `absences` (schoolId, status).
