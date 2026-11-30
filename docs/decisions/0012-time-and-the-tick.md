---
status: godkjent
dato: 2026-11-30
---

# 0012. Tid, tikket og stilletid

## Kontekst

Bølger, frister, stilletid og angrefrist handler om tid. Til steg 7 startet matchingen
bare når admin kalte `runMatchingNow`, og en tatt vakt ble aldri bekreftet. Systemet
må gå av seg selv, og det må kunne testes uten å vente i sanntid.

## Beslutning

**Ett tikk i minuttet.** Cloud Scheduler kjører `tick` hvert minutt. For hver skole
spør det den rene funksjonen `planTick` (`functions/src/domain/tick_plan.ts`) hva som
skal skje nå, og gjør det i denne rekkefølgen:
1. **Eskaler** oppdrag i `offering` som har passert fristen, eller er over: oppdraget
   blir `escalated`, sendte tilbud `expired` og køede `withdrawn`. Varsel og rangert
   liste kommer i steg 8.
2. **Bekreft** tatte oppdrag der angrefristen er ute (`confirmClaim`). Det skjer 0 til 60
   sekunder etter fristen. Cloud Tasks gir presis tid, men legges bare til hvis
   minuttet blir et problem.
3. **Kjør bølger** for oppdragene som er klare, og bare dem (`runMatching` med en liste
   over oppdrag).

**Bølgereglene følger hastegraden akkurat nå.** Et oppdrag som var rolig i går kveld,
kan være haster i morgen tidlig, og får da kortere intervall.

**Batchvindu.** Et nytt oppdrag venter `batchWindowSeconds` fra bølgeregelen (90 s for
rolig og normal, 30 for haster, 0 for kritisk) før første bølge, så fravær som meldes
samtidig matches sammen (plan 5.2 steg 3). Første bølge kjøres også i stilletiden, så
tilbudene ligger klare.

**Stilletid.** Ingen bølger sendes mellom `quietHours.start` og `end`, lokal tid.
Vinduet kan gå over midnatt. Stilletiden gjelder også kritiske oppdrag, med mindre
skolen setter `quietHours.allowCritical`. Fristen regnes fra første utsending
(`firstDispatchAt`), ikke fra kjøringen: et fravær meldt 21:30 får fristen fra 06:30.
Intervallet til neste bølge regnes på samme måte.

**Første bølge starter alltid fristen.** Oppdraget går fra `pending` til `offering`
også når ingen var aktuelle. Da venter det på neste bølge eller eskaleres ved fristen,
i stedet for å bli liggende som `pending`. Dette endrer valget i 0009.

**Tidsspoling i emulatoren.** `npm run clock -- +9h` lagrer en forskyvning i
`devClock/offset`, og alle functions legger den til ekte tid. Bare i `demo-`prosjekter:
i det ekte prosjektet leses dokumentet aldri. `npm run tick` kjører ett tikk, siden
emulatoren ikke kjører planlagte functions av seg selv.

**Nattjobb.** `nightly` klokka 02:00 sletter `callResults` som er eldre enn et døgn.
Læringsjobben for vikarstatistikk kommer senere.

## Konsekvenser

- Alt som har med tid å gjøre, er rene funksjoner med tester rundt midnatt, stilletid og
  sommertid.
- Ett minutt er den minste tidsenheten for bølger og bekreftelser.
- Tilbud er fortsatt `queued` til utsendingen kommer i steg 8. Utsendingen sender dem
  når `maySendAt` sier ja.
