---
status: godkjent
dato: 2026-11-24
---

# 0009. Datatilgang, roller og svar på forespørsler

## Kontekst

I steg 4 møter matchemotoren databasen, og vikarene kan svare. Det krever faste valg
for hvordan functions leser og skriver, hvem som er hvem, hva en vikar får se, og
hvordan et svar blir riktig også når nettet er dårlig og folk trykker to ganger.

## Beslutning

**Kodek og validering.** All lesing og skriving i functions går via `src/data/`.
Tidspunkt er ISO-tekst i koden og `Timestamp` i Firestore. Skjemaet bestemmer hvilke
felt som er tidspunkt, så fritekst som ligner en dato forblir tekst. Hvert dokument
valideres mot skjemaet både når det skrives og når det leses, og det skrives alltid
hele dokumenter, aldri delvise oppdateringer.

**Faste dokument-ID-er**, så en gjentatt skriving treffer samme dokument:

| Samling | ID |
|---|---|
| `offers` | `{shiftId}_{substituteId}` (høyst ett tilbud per vikar per oppdrag) |
| `decisions` | `{shiftId}_{wave}` (vakten mot å kjøre samme bølge to ganger) |
| `assignments` | samme som tilbudet de kommer fra |
| `availability` fra «utilgjengelig hele dagen» | `{substituteId}_{dato}_day` |
| `callResults` | SHA-256 av vikar-ID og idempotensnøkkel |

ID-ene leses aldri tilbake til feltverdier. Koden bruker alltid feltene.

**Roller som custom claims** på brukeren i Firebase Auth (`AuthClaims` i
`common.schema.json`): `tenantId`, `schoolIds`, `role` (`staff` eller `substitute`),
`staffId` eller `substituteId`, og `admin`. En vikar er aldri admin. Både
callables og Firestore-reglene leser rettighetene herfra. Claims settes ved første
innlogging i steg 6.

**Hva en vikar ser** (open-questions 4, foreløpig det strengeste): egne tilbud når de er
sendt, oppdrag vikaren har et sendt tilbud på eller har fått, egne tildelinger, egen
profil og egen historikk. Ingenting om andre. Det er lett å åpne mer senere, vanskelig
å stramme inn.

**Matchekjøring.** `runMatching` leser inndata utenfor transaksjonen, kjører `match()`
og skriver i én transaksjon med vakt per oppdrag: oppdraget må ha samme status som da
det ble lest, og beslutningen for bølgen må ikke finnes. Bølgenummeret er én mer enn
høyeste beslutning for oppdraget. Første bølge setter fristen (`deadlineAt`) fra
bølgetabellen, og alle tilbud på oppdraget utløper med den. Oppdraget går fra `pending`
til `offering` først når det finnes minst ett tilbud. Oppdrag forbi fristen hoppes over
og venter på eskalering (steg 8). Tilbud lages som `queued`, utsending kommer i steg 8.

**Svar.** Hvert svar er én transaksjon med tjenerens klokke (regel 5):
- `claimShift`: tilbudet må være sendt og ikke utløpt, og oppdraget må være `offering`.
  Svaret lagres i `callResults`, så samme nøkkel gir samme svar uten nye endringer.
  Andres tilbud og tilbud som ikke finnes gir begge `ikke_din`. Et tilbud som ikke
  lenger er åpent gir `utloept`, og et tatt oppdrag gir `allerede_tatt`.
- `undoClaim` innen angrefristen (`undoWindowSeconds`): oppdraget går tilbake til
  `offering`, og tilbudet blir `undone` for godt.
- `confirmClaim` etter angrefristen: oppdraget blir `confirmed`, tildelingen lages, og
  de andre åpne tilbudene lukkes (sendte blir `superseded`, køede `withdrawn`). Steg 7
  planlegger kallet.
- `declineOffer`: tilbudet blir `declined`. «Utilgjengelig hele dagen» gjelder
  oppdragets lokale dag, fra nå eller midnatt. Ingen grunn lagres.

**Rene regler, tynn Firestore-kode.** Hva som skal skje avgjøres av rene funksjoner i
`src/domain/` (`transitions.ts`, `answer_rules.ts`, `matching_plan.ts`), som testes
uten database. Transaksjonene i `src/services/` leser, spør og skriver.

## Konsekvenser

- Dobbelttrykk, gjentatte kall og to samtidige matchekjøringer gir ikke duplikater.
- En vikar som tok et oppdrag rett før en kjøring kan i sjeldne tilfeller få et tilbud
  som kolliderer. Neste kjøring ser det, og vikaren kan si nei.
- Første utsending regnes fra kjøringen til stilletid kommer i steg 7.
- `callResults` vokser til opprydding kommer i steg 7.
