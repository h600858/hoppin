# Utsending

Meldingene ut (steg 8A, decisions/0013). Alt her er rent, unntatt gatewayene.

- `texts.ts`: byggeklossene (dato, tid, klasser, fag) og pushtekstene.
- `offer_sms.ts`: SMS-en som spør (plan 8.3), i ett segment.
- `gsm7.ts`: GSM-7-alfabetet, segmenter og `toGsm7`.
- `outgoing_guard.ts`: regel 11 på den ferdige teksten.
- `gateways.ts`: `SmsGateway` og `PushGateway`, loggende gateways, hviteliste (regel 7),
  FCM og `selectGateways`.
- `short_code.ts`: koden i `innhopp.no/s/{kode}`.
- `answer_page.ts`: svarsiden, tilstand og HTML.

Hva som sendes når, bestemmer `planDispatch` i `src/domain/dispatch_plan.ts`.
Transaksjonene ligger i `src/services/dispatch.ts` og `src/services/answer_link.ts`.

Miljøvariabler for functions (i `functions/.env.<prosjekt>`):
- `SMS_WHITELIST`: kommaseparerte E.164-numre som SMS kan nå utenom prod.
- `INNHOPP_ENV`: bare `prod` fjerner hvitelisten.
- `SMS_WEBHOOK_KEY`: delt hemmelighet for `smsDeliveryReport` (decisions/0014).

Eskaleringen (pakke, varsel og handlinger) ligger i `src/services/escalation.ts`.
