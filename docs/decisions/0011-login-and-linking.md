---
status: godkjent
dato: 2026-11-30
---

# 0011. Innlogging og kobling til registeret

## Kontekst

Vikarer, ansatte og administratorer skal logge inn, og systemet må vite hvem de er:
hvilken person i `staff` eller `substitutes`, hvilken kommune og skole, og om de er
admin. Formen på rettighetene er bestemt i 0009 (`AuthClaims`). Her bestemmes hvordan en
innlogging får dem.

## Beslutning

**Telefon og kode overalt.** Mobilappen og admin-web bruker samme innlogging: Firebase
Auth med telefonnummer og engangskode på SMS. Rektor er også ansatt med telefonnummer,
så én mekanisme dekker alle. E-post kan legges til senere uten å endre modellen
(open-questions 5).

**Kobling med en callable.** Rett etter innlogging kaller appen `linkAccount`. Den:
1. tar telefonnummeret fra det verifiserte tokenet, aldri fra noe appen sender
2. finner alle i `staff` og `substitutes` med nummeret
3. lar den rene funksjonen `decideLink` avgjøre (`functions/src/domain/claims.ts`)
4. ved kobling: skriver `authUid` på personen og setter claims fra `claimsFor`
5. ellers: fjerner eventuelle claims og svarer `ikke_registrert`, `ingen_tilgang`
   eller `flere_roller`

Appen henter så et nytt token, så de nye claims er med. Blocking functions ble vurdert,
men krever Identity Platform i det ekte prosjektet og er vanskeligere å teste.

**Regler for tilgang** (`claimsFor`):
- ansatte har tilgang når `active`, og er admin når `isSchoolAdmin`
- vikarer har tilgang så lenge status ikke er `left`, også i pause, og er aldri admin
- bare personer med tilgang teller ved kobling: en vikar som har sluttet, stopper ikke en
  ny ansatt med samme nummer

**Ett nummer, én person.** Har flere personer med tilgang samme nummer, gjetter ikke
systemet. Innloggingen kobles ikke, og admin får en oppgave (`ambiguous_login`) uten
telefonnummer. Flere roller per bruker vurderes når skolene har svart (open-questions 16).

**Claims holdes oppdatert.** Triggerne `onStaffWritten` og `onSubstituteWritten`
regner ut claims på nytt når en person endres (`claimsUpdates`), og rører bare Auth når
noe som betyr noe er endret. Mister en person tilgangen, fjernes claims og alle
innlogginger blir ugyldige med en gang (`revokeRefreshTokens`). Andre endringer når
appen ved neste token (innen en time).

**Appene.** `AuthService` i `packages/domain` skjuler Firebase. `AuthCubit` i
`packages/ui` styrer stegene, og go_router sender hver rolle til sin startside. Admin-web
slipper bare inn administratorer. Firestore-reglene stopper uansett alle andre.

## Konsekvenser

- Ingen ekte SMS før steg 12. I emulatoren står koden i Emulator UI. I det ekte
  prosjektet sender Firebase Auth SMS-en, og testnumre settes opp i konsollen.
- En som får nytt nummer, må få det rettet i registeret før de kan logge inn.
- Første innlogging krever nett mot functions. Senere åpninger bruker lagret innlogging.
