# Status

Sist oppdatert: 2026-11-30 (steg 5)

## Gjort

**Steg 1: Grunnmur og kontekst** er ferdig.

- **1.1 Workspace:** Dart pub workspace med `apps/mobile` (Android, iOS),
  `apps/admin_web` (web), `packages/domain` (ren Dart), `packages/data` og
  `packages/ui`. Én `pubspec.lock` i rota. `.gitattributes` med LF.
- **1.2 Kontekst:** CLAUDE.md, STATUS, open-questions, beslutningsnotat 0001 til 0005.
- **1.3 Functions:** TypeScript 6 (strict), ESLint 10 med regler som håndhever regel 1
  og 6, Vitest. Clock-provider i `src/domain/clock.ts`. `hello`-callable med ren
  handler og tynn `onCall` i `index.ts`, region europe-north1.
- **1.4 Firebase:** `firebase.json` og `.firebaserc` (`demo-innhopp`), emulatorer for
  Auth, Firestore, Functions og Hosting. `firestore.rules` nekter alt, med regeltester
  mot `demo-innhopp-test`. Vitest-prosjektene `unit` og `emulator`.
- **1.5 Oppkobling:** `InnhoppBackend` i `packages/data` kobler til emulatorene
  (10.0.2.2 på Android, 127.0.0.1 ellers). `HelloService` i domain, Firebase-
  implementasjon i data, `ConnectionCheckView` i ui. Begge appene viser svaret fra
  `hello`. Widget-tester med falsk service.
- **1.6 CI og mapper:** GitHub Actions med tre jobber (Flutter, functions, regler).
  README i mapper som fylles senere. Repo: github.com/h600858/hoppin.

**Steg 2: Datamodell** er ferdig på TypeScript-siden.

- **2.1:** decisions/0006 (feltnavn, tid, struktur) og 0007 (statusmaskin for tilbud).
- **2.2:** statusmaskiner for oppdrag og tilbud i TypeScript og Dart, testet mot
  `shared/fixtures/state-machines/`.
- **2.3 og 2.5:** JSON Schema for alle 14 samlinger og `callables.json`.
  TypeScript-typer genereres med `npm run gen:types`, og `validate` og
  `validateCallable` sjekker data mot skjemaene med ajv.
- **2.4 og 2.5:** Dart-modeller for alle 14 samlinger i `packages/domain`, med
  `FieldReader` som sjekker de samme reglene som skjemaene. **Ikke verifisert
  ennå:** Dart-delen er skrevet uten tilgang til Dart og ligger ukommittet. Kjør
  `dart format`, `dart test` og `flutter analyze` før commit.
- **2.6:** seed for Bjørkelia skole (`npm run seed`), data i
  `shared/fixtures/bjorkelia/`, validert og sjekket for sammenheng i testene.

**Steg 3: Matchemotoren** er ferdig (decisions/0008), i `functions/src/matching/`:

- **3.1:** typer, sjekk av konfigurasjonen, lokal tid med sommertid, hastegrad.
  Nytt skjema `substituteStats`, og `formalCompetence` og
  `maxOpenOffersPerSubstitute` i `schoolConfigs.filters`.
- **3.2:** ni harde filtre i fast rekkefølge, med `open_offer` som nytt filter.
- **3.3:** poengfunksjonen med sju ledd og bonus for nye vikarer.
- **3.4:** egen min-kostnad maks-flyt, testet mot brute force.
- **3.5:** `match()` med forrang for akutte oppdrag og deterministiske
  uavgjort-regler, `canonicalInput()` for input-hashen. Beviset: seks klasser mot
  tjue kandidater, høyere totalscore enn grådig og ingen dobbelt spurt.
- **3.6:** korte norske begrunnelser til vikaren og til skolen, uten fritekst fra
  input (regel 11).

**Steg 4: Firestore, transaksjoner og regler** er ferdig (decisions/0009), med
alle emulatortester grønne.

- **4.1 Datatilgang:** `src/data/` med én `firebase-admin`-oppstart, kodek som gjør
  ISO-tekst om til `Timestamp` etter skjemaet og validerer begge veier, og typede
  `readDoc`, `readQuery`, `writeDoc` og `createDoc`. Nye skjemadeler: `AuthClaims`
  (roller som custom claims), samlingen `callResults` (idempotens) og callablen
  `runMatchingNow`. Hjelpere for emulatortester i `src/testing/emulator.ts`, med eget
  demo-prosjekt per testfil.
- **4.2 Statusendring:** `transitionShift` og `transitionOffer` i
  `src/services/transition.ts`, med de rene reglene i `src/domain/transitions.ts`.
  Hver endring av oppdrag gir en hendelse i `shifts/{id}/events`.
- **4.3 Matchekjøring:** `runMatching` (henting, `match()`, SHA-256, skriving i én
  transaksjon med vakt per oppdrag) og admin-callablen `runMatchingNow`.
- **4.4 Ja og angre:** `claimShift` med idempotens og tjenerens klokke, `undoClaim`
  innen angrefristen, og `confirmClaim` som låser oppdraget, lager tildelingen og
  lukker de andre tilbudene. Reglene er rene funksjoner i `src/domain/answer_rules.ts`.
  Test med 20 samtidige ja der nøyaktig én får oppdraget.
- **4.5 Nei:** `declineOffer`, der «utilgjengelig hele dagen» gir en `availability`
  for resten av oppdragets lokale dag (`src/domain/local_day.ts`, med sommertid).
- **4.6 Regler:** fullstendige regeltester per rolle og samling i
  `src/rules/firestore.rules.emulator.test.ts`, og et skjelett i `firestore.rules`
  med regler for hver samling.
- **4.7 CI:** jobben `emulator` kjører alle emulatortester. `firestore.indexes.json`
  har indeksene spørringene trenger.

**Steg 5: Fra fravær til oppdrag** er skrevet (decisions/0010), men venter på tre
funksjoner Eirik skriver inn (se neste steg).

- **5.0 Bygd for endring:** decisions/0010 med sju prinsipper, og en seksjon i
  CLAUDE.md. Oppskrift for skjemaendringer.
- **5.1 Skjema:** et oppdrag er én person, én dato og én rolle, med en liste over
  timer (`lessons`). `className`, `subject` og `grade` på oppdraget er borte. Ny
  samling `adminTasks` for det som trenger et menneske. Dart-modellene `Shift`,
  `Lesson` og `AdminTask` er oppdatert.
- **5.2 Matchemotoren:** klassesperre på en av klassene utelukker, formell
  kompetanse sjekkes per time, og fagtreff, klassekjennskap og ønsket trinn er
  snitt vektet etter varighet (`byLessonDuration`). Begrunnelsene nevner alle fag
  og den klassen vikaren kjenner best. `ALGORITHM_VERSION` er `flow-2`.
- **5.3 Behovsbyggeren:** `src/domain/shift_builder.ts` lager ett oppdrag per dato og
  rolle fra timeplanen, med sommertid, delvis overlapp (hele timen tas med) og
  ferdige timer. Over 14 dager blir det ingen oppdrag, men en oppgave til admin.
- **5.4 Oppretting:** `createShift` (hendelse fra `null` til `pending`),
  `buildShiftsForAbsence` i én transaksjon og triggeren `onAbsenceCreated`.
- **5.5 Tilbaketrekking:** callablen `withdrawAbsence`. Åpne oppdrag og tilbud
  trekkes. Oppdrag en vikar har tatt, står urørt og gir en oppgave til admin.
  Forslagene til admin per oppgavetype ligger i `src/domain/admin_tasks.ts`.
- **5.6 Tester:** fravær til oppdrag til matching og tilbake på Bjørkelia, kjørt mot
  minnedatabasen (43 av 43 grønne). Regler for `adminTasks`.

## Neste steg

1. Eirik skriver inn `byLessonDuration`, `planShiftsForAbsence` og `decideWithdraw`
   (koden står i gjennomgangen). Til da er 64 enhetstester røde og lint feiler.
2. Kjør `dart test` i `packages/domain` og `npm run test:emulator:ci` i `functions`.
3. **Steg 6:** innlogging med telefon, custom claims og koblingen til ansatt eller vikar.

## Prøv selv i emulatoren

1. `cd functions; npm run emulators` og i et nytt vindu `npm run seed`.
2. I Emulator UI (http://127.0.0.1:4000), Firestore: lag et dokument i `absences`
   med alle feltene i `absence.schema.json`: `tenantId: "fjellvik"`,
   `schoolId: "bjorkelia"`, `staffId: "staff-5a"`, `startsAt` og `endsAt` som
   Timestamp rundt en torsdag, `comment: null`, `source: "staff"`,
   `status: "active"`, `reportedAt` (Timestamp) og `reportedBy: "staff-5a"`.
3. Triggeren lager oppdraget. Det ligger i `shifts` med seks timer i `lessons` og
   `status: "pending"`, og hendelsen ligger i `shifts/{id}/events`.
4. `runMatchingNow` krever innlogging som admin, som kommer i steg 6. Til da viser
   emulatortesten «feeds matching» i `src/services/absence.emulator.test.ts` resten.

## Kjente problemer

- **Emulatortestene for steg 5 og Dart-endringene er ikke kjørt** i miljøet de ble
  skrevet i. Kjør `npm run test:emulator:ci` og `dart test` før commit.
- Firestore-reglene kan ikke sjekke innholdet i lister. En vikar kan lagre ugyldige
  verdier i `preferences.weekdays`, og da feiler lesingen av vikaren i matchingen.
  Løses før appen tar i bruk preferanser (steg 6): endring via callable, eller
  matching som hopper over én ugyldig vikar.
- Tidskollisjon gjelder hele oppdraget, også fritimer mellom timene.
- Grensen på 14 dager for langtidsfravær er en konstant (`MAX_ABSENCE_DAYS`). Flyttes
  til `schoolConfigs` hvis skolene vil ha ulike grenser.
- Ingen skoleruteplan ennå: byggeren lager oppdrag også på fridager og i ferier hvis
  timeplanen gjelder.
- Fravær uten person (ledig stilling) gir ingen oppdrag. Admin lager dem i steg 11.
- Tilbud lages som `queued` og sendes ikke før steg 8. For å prøve `claimShift`
  for hånd i emulatoren må tilbudet settes til `sent` i Emulator UI.
- `confirmClaim` kalles bare fra tester til steg 7 planlegger den ved angrefristens slutt.
- Fristen og første utsending regnes fra kjøringen, uten stilletid (steg 7).
- `callResults` ryddes ikke ennå (steg 7).

- Flutter 3.29.3 / Dart 3.7.2 lokalt og i CI. `flutter upgrade` er ikke gjort. Når den
  gjøres: oppdater `sdk` i alle pubspec-filene og `flutter-version` i CI.
- Appene viser bare en midlertidig tilkoblingsskjerm. Tittelen er fortsatt «Hoppin».
- Nærhet i poengfunksjonen bruker 20 minutter reisetid for alle til vi har data.
- Vitest varsler om ESM-syntaks i `vitest.config.ts` i en CommonJS-pakke. Det er
  bare en advarsel, men kan ryddes ved å gi filen navnet `vitest.config.mts`.
- Node 24 er preview i Cloud Functions (se decisions/0003 og open-questions 9).
- Ingen deploy-oppsett ennå. Kommer i steg 12.
- `npm install` på Windows kan skrive en ufullstendig `functions/package-lock.json`
  (valgfrie plattformpakker mangler). Da feiler `npm ci` i CI med «Missing: ... from
  lock file». Løsning: fyll inn låsefilen på Linux med
  `npm install --package-lock-only` og commit den.
