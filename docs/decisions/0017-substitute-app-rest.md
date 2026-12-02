---
status: godkjent
dato: 2026-12-02
---

# 0017. Resten av vikarappen: Mine oppdrag, profil, utilgjengelig og innsyn

## Kontekst

Steg 9B2 gjør ferdig vikarappen fra skisse 04 og MineOppdrag.html. Backend for alt
dette kom i steg 9A (decisions/0015). Eirik valgte forslagene 1 til 6 i planen.

## Beslutning

**Mine oppdrag bygges av de samme strømmene som Dagen min.** `buildMyShifts` i
`packages/domain` gjør tilbud, oppdrag og tildelinger om til listen. Det som er hennes,
er tildelinger som ikke er avlyst, og ja innen angrevinduet (oppdraget er `claimed` og
tildelt henne). Merkelappene er Venter på bekreftelse, Bekreftet og Fullført.
Tidligere går 30 dager tilbake. `DayCubit` bygger begge listene, så de to fanene alltid
er enige og ingenting leses to ganger.

**Profilen er levende.** `ProfileCubit` lytter på profilen, statistikken, skolene og
periodene. Lagrer hun nye preferanser eller en periode, endres skjermen når Firestore
har det, ikke fordi appen gjetter. Fagene settes av skolen og vises bare.

**«Sagt ja til» i stedet for «svart på» (punkt 2a).** Statistikken teller tilbud og ja,
ikke nei, så svarandelen kan ikke regnes ut. Profilen viser derfor andelen hun har sagt
ja til. Antall svar legges til når statistikkjobben lages.

**Preferanser på egen side med Lagre (punkt 4a).** Utkastet sjekkes i appen med de samme
avslagene som serveren, så de vanligste feilene fanges før noe sendes. Serveren sjekker
uansett.

**Utilgjengelig som hele dager (punkt 3a).** Hurtigvalgene er «Resten av i dag», «I
morgen» og «Velg dager» med Flutters datovelger på norsk. En dag går fra midnatt til
midnatt på telefonen, og slutten er utenfor perioden, som på serveren. Svaret viser
hvor mange åpne tilbud som ble avslått, og ber henne ringe skolen om oppdrag hun
allerede har. Bare perioder hun har satt selv, kan fjernes i appen.

**Innsyn som skjerm (punkt 5a).** «Alt som er lagret om meg» henter alt med `myData`
én gang når skjermen åpnes. Klassesperrer vises med den interne begrunnelsen, slik
plan 6.2 og `myData` gjør. Om det er riktig, er åpent spørsmål 29.

**Telefonnummer.** Åtte siffer sjekkes før 00 som utenlandsprefiks. Åtte siffer som
starter med 00, kan aldri være et gyldig utenlandsk nummer, men er de oppdiktede
numrene i Bjørkelia-seeden.

## Konsekvenser

- Ingen nye pakker. Klokke- og datovelgeren kommer fra Flutter, på norsk fra
  `flutter_localizations` (decisions/0016).
- Tre nye sider i fullskjerm: `/vikar/preferanser`, `/vikar/utilgjengelig` og
  `/vikar/mine-data`. De åpnes med `push`, så Lukk går tilbake dit hun kom fra.
- Skjermtestene lager cubitene med `BlocProvider(create: ...)` og venter aldri på
  `close()`. En skjermtest går på en falsk klokke, og `close()` blir ferdig på den ekte.
