---
status: godkjent
dato: 2026-11-30
---

# 0013. Utsending: push, SMS og svarlenken

## Kontekst

Til steg 7 ble tilbudene laget og lå i kø (`queued`), men ingen fikk vite om dem.
Plan 8 beskriver en trapp med push først og SMS som reserve, SMS som aldri kan nå
ekte numre i test (regel 7), meldinger uten personopplysninger (regel 11), en
nødbryter og et tak per døgn. SMS-leverandør krever selskap, konto og
databehandleravtale, og venter til steg 12.

## Beslutning

**Utsendingen går i tikket.** Etter bølgene sender tikket det som er klart
(`dispatchSchool` i `functions/src/services/dispatch.ts`). Den rene funksjonen
`planDispatch` (`functions/src/domain/dispatch_plan.ts`) bestemmer hva som går ut nå:

1. Push først.
2. SMS når pushen ikke er åpnet etter `smsFallbackDelaySeconds` (120), eller med en
   gang når pushen feilet.
3. Push og SMS samtidig når oppdraget haster eller er kritisk.
4. Bare SMS til vikarer uten registrert enhet, eller som har valgt SMS.
5. Når oppdraget er tatt eller avlyst: push, aldri SMS (`onOfferWritten`).

Rundt trappen: stilletiden gjelder (`maySendAt`), `dispatchEnabled: false` stopper
alt mens matchingen går videre, og `maxSmsPerDay` stopper SMS (push går fortsatt)
og gir skolen en oppgave (`sms_cap_reached`).

**Én melding, ett dokument.** Hver push og SMS lagres i `messages` med teksten, før
gatewayen kalles (`pending`), og oppdateres med svaret. ID-en er
`{offerId}_{kind}_{channel}`, så et tikk som kjøres to ganger aldri sender to ganger.
En melding som blir stående `pending` etter et krasj, sendes ikke på nytt: én tapt
SMS er bedre enn to, og fristen eskalerer uansett.

**Gateways bak grensesnitt.** `SmsGateway` og `PushGateway` (`src/dispatch/gateways.ts`)
har `send`, og SMS har også `parseDeliveryReport`. Nå finnes:
- `logSms` og `logPush`: sender ingenting. Emulatoren og testene.
- `whitelistSms`: rundt enhver SMS-gateway. Numre som ikke står i `SMS_WHITELIST`,
  slippes aldri videre. Brukes overalt unntatt når `INNHOPP_ENV=prod`.
- `fcmPush`: FCM via `firebase-admin`, med FID og eldre token hver for seg.
I `demo-`prosjekter går alt til loggen. SMS går til loggen også i ekte prosjekter
til leverandøren er valgt i steg 12. Da er leverandøren én ny fil og én linje i
`selectGateways`.

**Push-enheter.** Samlingen `pushTokens` med dokument-ID lik SHA-256 av enhets-ID-en.
`idType` er `fid` (Firebase Installation ID, som FCM nå anbefaler) eller `token`
(registreringstoken, som FCM fortsatt tar imot). Appen registrerer med callablen
`registerPushToken` (steg 9). Enheter FCM sier er borte, slettes.

**Regel 11 to ganger.** Malene får bare fakta som er lov (`OfferTextFacts`: skole,
rolle, tid, klasser, fag). I tillegg sjekker `checkOutgoing` den ferdige teksten mot
navnet på den som er borte, fraværskommentaren og en liste med ord om helse og
fraværsgrunn. Feiler sjekken, sendes ingenting, og skolen får en oppgave
(`message_blocked`).

**SMS i ett segment.** Teksten er GSM-7 (`toGsm7`), og forkortes i trinn til den får
plass i 160 tegn: uten fag, så uten klasser. Lenken står alltid sist.

**Svarlenken.** `innhopp.no/s/{kode}`, der koden er åtte tilfeldige tegn uten
tegn som kan forveksles (`shortLinks`). Lenken er knyttet til ett tilbud og utløper når
oppdraget er over. Siden er lett HTML fra functionen `answerPage`, som Hosting
sender `/s/**` til. Å åpne siden svarer aldri på noe. Bare knappene gjør det (POST),
med de samme svarfunksjonene som appen. Siden laster ingenting fra andre nettsteder
og sender ikke lenken videre som referrer. Kan senere byttes til en omdirigering og
et nytt grensesnitt uten at funksjonaliteten endres.

## Konsekvenser

- Hele løkka går av seg selv i emulatoren: fravær, bølge, melding, svar via lenken,
  bekreftelse. `npm run messages` viser hva som ville blitt sendt, med lenke.
- Ingen ekte SMS kan sendes før steg 12, og selv da bare til hvitelisten utenom prod.
- Handlingsknapper i pushen krever trolig rene datameldinger som appen viser selv.
  Det avgjøres i steg 9, og kan endre meldingsformatet i `fcmPush`.
- Tre nye indekser: `offers` (schoolId, status), `messages` (schoolId, channel,
  createdAt) og `pushTokens` (personKind, personId).
