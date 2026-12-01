---
status: godkjent
dato: 2026-12-01
---

# 0015. Vikarappen: lesing fra Firestore, skriving via callables

## Kontekst

Vikarappen (steg 9) skal vise tilbud, oppdrag og profil, og la vikaren svare, rette
når hun vil jobbe, sette seg utilgjengelig og se hva som er lagret om henne. Til nå
kunne appen skrive preferanser og utilgjengelighet rett i Firestore. Reglene kan ikke
sjekke innholdet i lister (open-questions og STATUS fra steg 6), og en ny periode
burde også avslå åpne tilbud i perioden.

## Beslutning

**Lesing som strømmer, skriving via callables.** Appen leser egne tilbud (ikke køede),
oppdrag den har tilbud på eller har, tildelinger, utilgjengelighet, profil og
statistikk som strømmer fra Firestore (`SubstituteData`), slik reglene fra steg 4
tillater. Alt den gjør, går gjennom callables (`SubstituteActions`), som sjekker mot
`callables.json`:
- `claimShift`, `undoClaim` og `declineOffer` (fra steg 4)
- `markOfferOpened`: setter `openedAt` på pushen, så SMS-reserven stopper
- `updatePreferences`: bare `preferences`, med sjekk av at dagen starter før den
  slutter og at minst én ukedag er valgt
- `setUnavailable` og `removeUnavailable`: perioden lagres med en ID laget av vikar,
  start og slutt. Køede tilbud i perioden trekkes, sendte avslås som «kan ikke», og
  oppdrag hun har, røres ikke, men listes så appen kan be henne ringe skolen
- `myData`: innsynet fra plan 10. Profil, statistikk, tilbud, tildelinger, perioder,
  meldinger og hvorfor hun ikke ble spurt de siste 30 dagene (`whyNotAsked`).
  Oppdrag vises som tid, skole, klasser og fag, aldri hvem som er borte (regel 11)

**Reglene stenges for skriving fra appen.** Vikaren kan ikke lenger skrive til
`substitutes` eller `availability`. Det er de eneste stedene en vikar kunne skrive.

**Push.** `firebase_messaging` henter registreringstokenet etter innlogging og sender
det til `registerPushToken` (`idType: "token"`), også når det fornyes. Et trykk på
pushen gir tilbudets ID, og appen kaller `markOfferOpened`. I emulatoren finnes ikke
FCM, så `EmulatorPushService` registrerer en stand-in-enhet: utsendingen behandler
vikaren som en med appen, pushen går til loggen, og SMS følger etter to minutter.

## Konsekvenser

- Kjent problem fra steg 6 er løst: preferanser og perioder kan ikke lenger lagres med
  ugyldige verdier.
- Android krever nå minst versjon 7.0 (`minSdk = 24`), fordi `firebase_messaging` 17
  bygger på Firebase BoM 35.
- iOS-push krever APNs-nøkkel og Apple-konto, og kommer med det ekte prosjektet i steg 12.
- Knappene rett i pushen og skjermene kommer i steg 9B.
