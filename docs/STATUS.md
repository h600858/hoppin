# Status

Sist oppdatert: 2026-12-04 (steg 11B)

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

**Steg 5: Fra fravær til oppdrag** er ferdig (decisions/0010).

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

**Steg 6: Innlogging og roller** er ferdig (decisions/0011).

- **6.1 Kobling:** `claimsFor`, `decideLink` og `claimsUpdates` som rene funksjoner i
  `src/domain/claims.ts`. Callablen `linkAccount` tar nummeret fra tokenet, kobler
  personen og setter claims. Triggerne `onStaffWritten` og `onSubstituteWritten`
  holder claims oppdatert og logger ut den som mister tilgangen. Nummer som finnes
  flere steder gir en oppgave til admin (`ambiguous_login`).
- **6.3 Flutter:** `AuthClaims`, `Session`, `AuthService` og `normalizePhoneNumber` i
  `packages/domain`. `FirebaseAuthService` i `packages/data` (telefon på mobil og web,
  `linkAccount`, nytt token). `AuthCubit`, innloggingsskjermene, en midlertidig
  innlogget-side og temaet fra designsystemet i `packages/ui`. go_router i begge appene:
  vikar til `/vikar`, ansatt til `/ansatt`, admin-web bare for administratorer.
  `FakeAuthService` i `package:ui/testing.dart` for tester.
- **6.4 Hardere matching:** et ugyldig vikardokument stopper ikke lenger matchingen
  for skolen. Det utelates og logges.
- **6.5 CI:** emulatorjobben starter også Auth-emulatoren.

**Steg 7: Tid og bølger** er ferdig (decisions/0012).

- **7.0 Skjema:** hver bølgeregel har `batchWindowSeconds`, og `quietHours` har
  `allowCritical`. Ny samling `devClock` (bare emulatoren).
- **7.1 Tidsspoling:** `loadClock` legger forskyvningen i `devClock/offset` til ekte
  tid i `demo-`prosjekter. `npm run clock`.
- **7.2 Stilletid:** `isQuietTime`, `maySendAt` og `firstDispatchAt` i
  `src/domain/quiet_hours.ts`. Fristen regnes fra første utsending.
- **7.3 Tikket:** `planTick` i `src/domain/tick_plan.ts` bestemmer første bølge,
  neste bølge, bekreftelse og eskalering. `runMatching` tar en liste over oppdrag.
  Første bølge setter alltid oppdraget til `offering`.
- **7.4 Kjøring:** `tick` hvert minutt (Cloud Scheduler), `npm run tick` i emulatoren,
  eskalering til `escalated`, og `nightly` som rydder `callResults`.
- **7.5 Tester:** en hel morgen på Bjørkelia med batchvindu, stilletid, bølge 2, ja,
  bekreftelse og eskalering. Alle tester grønne hos Eirik.

**Steg 8A: Utsending** er ferdig (decisions/0013).

- **8A.1 Skjema:** nye samlinger `messages` (hver push og SMS, med tekst og status),
  `pushTokens` (enheter, FID eller token) og `shortLinks` (koden i svarlenken). Nye
  oppgavetyper `sms_cap_reached` og `message_blocked`. Callablen `registerPushToken`.
- **8A.2 Tekstene:** GSM-7 og segmenter i `src/dispatch/gsm7.ts`, byggeklossene og
  pushtekstene i `src/dispatch/texts.ts`, SMS-en i `src/dispatch/offer_sms.ts`
  (`offerSms`), og regel 11-sjekken `checkOutgoing` i `src/dispatch/outgoing_guard.ts`.
- **8A.3 Gateways:** `SmsGateway` og `PushGateway` med loggende gateways, hviteliste
  for SMS utenom prod (regel 7) og FCM. `selectGateways` velger etter prosjekt og
  miljø. Ingen SMS-leverandør før steg 12.
- **8A.4 Utsenderen:** `planDispatch` i `src/domain/dispatch_plan.ts` (trappen fra plan
  8.1), `dispatchSchool` i tikket, nødbryter, døgntak, SMS etter uåpnet push, og
  `onOfferWritten` som sier fra med push når oppdraget er tatt eller avlyst.
- **8A.5 Svarsiden:** `innhopp.no/s/{kode}` som lett HTML fra functionen `answerPage`
  (skisse 03). Svar bare ved knappetrykk, med angreknapp i angrefristen.
- **8A.6 Tester:** en morgen med utsending etter stilletiden, hviteliste, SMS etter
  push, svar via lenken, beskjed når oppdraget er tatt, nødbryter, døgntak og
  regel 11-stopp, kjørt mot minnedatabasen (81 av 81 grønne). Regeltester for de
  nye samlingene. `npm run messages` viser meldingene i emulatoren.

**Steg 8B: Eskalering** er ferdig (decisions/0014).

- **8B.1 Skjema og statusmaskin:** `escalations` har `asked` og `alternatives`, og
  `resolution` har `new_wave`. `adminTasks` har `escalationId` og typene `escalation`
  og `delivery_failures`. `messages` har typene `escalation` og `assigned`. Nye
  overganger `escalated` til `offering` og til `withdrawn`, i TypeScript, Dart og
  fixturen. Callables `assignManually`, `sendNewWave` og `resolveEscalation`.
- **8B.2 Pakken:** `buildEscalation` i `src/domain/escalation_package.ts` (hvem som ble
  spurt, og topp fem), `internalAlternatives` i `src/domain/internal_alternatives.ts`,
  og `escalateShift` i `src/services/escalation.ts`, som skriver pakken og oppgaven i
  samme transaksjon som eskaleringen.
- **8B.3 Varsel:** `planEscalationAlerts` i `src/domain/escalation_alerts.ts`, og
  `alertEscalations` i tikket. Push til alle med en gang, SMS etter to minutter.
- **8B.4 Handlingene:** manuell tildeling med `decideManualAssignment` i
  `src/domain/manual_assignment.ts` og bekreftelse til vikaren, ny bølge med dobbel
  størrelse og egne tilbud til dem som ikke svarte, løst internt, og trukket fravær.
- **8B.5 Leveringsrapporter:** webhooken `smsDeliveryReport` med delt hemmelighet, og
  `delivery_failures` etter tre mislykkede SMS på rad.
- **8B.6 Tester:** en morgen der ingen sier ja, med pakke, varsel, alle handlingene og
  trukket fravær, og leveringsrapporter, kjørt mot minnedatabasen (104 av 104 grønne).

**Steg 9A: Det vikarappen står på** er skrevet (decisions/0015), med regelendringen.

- **9A.1 Callables:** `markOfferOpened`, `updatePreferences`, `setUnavailable`,
  `removeUnavailable` og `myData`, i `src/services/substitute_self.ts`. De rene delene:
  `checkPeriod` og `planUnavailable` i `src/domain/unavailable_plan.ts`, og
  `whyNotAsked` i `src/domain/not_asked.ts`.
- **9A.2 Regler:** testene sier nå at en vikar ikke kan skrive til `substitutes` eller
  `availability`. Det går via callablene.
- **9A.3 Datalaget i Dart:** modellen `SubstituteStats`, `MyData` for innsynet,
  grensesnittene `SubstituteData`, `SubstituteActions` og `PushService` i
  `packages/domain`, Firebase-implementasjonene i `packages/data`, og falske
  implementasjoner i `package:ui/testing.dart`.
- **9A.4 Push:** `firebase_messaging` registrerer enheten etter innlogging og sier fra
  når en push åpnes. `EmulatorPushService` i emulatoren. Android krever nå `minSdk 24`.
- **9A.5 Tester:** callablene mot minnedatabasen (119 av 119 emulatortester grønne),
  `MyData` mot fixturene, og app-tester for push.

**Steg 9B1: Morgenen i vikarappen** er skrevet (decisions/0016). **Ikke verifisert
ennå:** Dart-koden er skrevet uten tilgang til Dart.

- **9B1.1 Dagen min:** `buildDayOverview` i `packages/domain` (én rad per oppdrag, fem
  merkelapper, mørk linje for åpne tilbud, prikker i ukestripen), `DayCubit` og
  `DayView` i `packages/ui`.
- **9B1.2 Forespørselen:** `OfferAnswerCubit` og `OfferView`: ja, nei, nei for hele
  dagen, angre innen angrevinduet og nedtelling. Svar fra pushen gis én gang når
  tilbudet er lest.
- **9B1.3 Knapper i pushen:** `fcmPush` sender tilbud og «tatt» som rene datameldinger.
  Appen viser dem med knapper (`offer_notifications.dart`), også når den er lukket.
  `PushService.taps` med `PushTap`. Desugaring og mottaker i Android-bygget.
- **9B1.4 Skall og norsk:** bunnmeny (Dagen, Mine oppdrag, Profil) i en `ShellRoute`,
  forespørselen i fullskjerm på `/vikar/tilbud/:id`, `flutter_localizations` med `nb`.
- **9B1.5 Tester:** domene, formattering, begge cubitene, begge skjermene, skallet,
  varsel-hjelperne i data og app-tester for push med ja og nei.

**Steg 9B2: Resten av vikarappen** er skrevet (decisions/0017). **Ikke verifisert
ennå:** Dart-koden er skrevet uten tilgang til Dart.

- **9B2.0 Rettelse:** `normalizePhoneNumber('00000101')` ga `null`, så innlogging med
  Bjørkelia-numrene feilet i appen og i to tester. Åtte siffer sjekkes nå først.
- **9B2.1 Mine oppdrag:** `buildMyShifts` i domain, bygget av `DayCubit`.
  `MyShiftsView` med Kommende og Tidligere, gruppert per dag, og antall denne uka mot
  maks dager.
- **9B2.2 Profil:** `ProfileCubit` og `ProfileView` som skisse 04, med Logg ut.
- **9B2.3 Når jeg vil jobbe:** `PreferencesCubit` og `PreferencesView`, lagret med
  `updatePreferences`.
- **9B2.4 Sett meg utilgjengelig:** `UnavailableCubit` og `UnavailableView` med
  hurtigvalg, norsk datovelger og listen over perioder.
- **9B2.5 Innsyn:** `MyDataCubit` og `MyDataView` med alt fra `myData`.
- **9B2.6 Tester:** domene, formattering, alle cubitene, alle skjermene og app-tester
  for navigasjonen.

**Steg 10A: Lærerappen, backend** er skrevet (decisions/0018). TypeScript er sjekket
her mot minnedatabasen; regeltestene krever ekte emulator.

- **10A.1 `reportAbsence`:** callable som melder fravær, bygger oppdragene med en gang og
  svarer med oppdragene og første utsending. Idempotent med en ID laget av nøkkelen.
- **10A.2 Eirik skriver:** `planAbsenceReport` (perioden i skolens tid, tre avslag) og
  `isNewlyCovered` (når alt er dekket). Testene ligger klare.
- **10A.3 Beskjed til vikaren:** `substituteNote` på fravær og oppdrag. Sjekkes mot regel
  11 når den meldes, og stoppes av vakten hvis den havner i SMS eller push.
- **10A.4 Dekket:** `onShiftWritten` sender én push til den som er borte når alle timene
  har vikar. Ny meldingstype `covered`.
- **10A.5 Regler:** appen skriver ikke lenger i `absences`.
- **10A.6 Tester:** enhetstester, emulatortester for callablen og pushen, regeltester,
  skjema og fixturer, og Dart-modellene for de nye feltene.

**Steg 10B: Lærerappen** er skrevet (decisions/0019). **Ikke verifisert ennå:**
Dart-koden er skrevet uten tilgang til Dart.

- **10B.1 Domene:** `StaffData` og `StaffActions` med `AbsenceRequest` og
  `AbsenceReceipt`. Eirik skriver `lessonsOn` (timene hennes en dag) og
  `coverStatusOf` (dekket, venter eller trukket). Testene ligger klare.
- **10B.2 Data:** `FirestoreStaffData` (profil, fravær, oppdrag og timeplan) og
  `FirebaseStaffActions` (`reportAbsence` og `withdrawAbsence`).
- **10B.3 Mine fravær:** `StaffHomeCubit` og `StaffHomeView` på `/ansatt`, med «2 av 3
  timer dekket» som endres med en gang, og Logg ut i menyen.
- **10B.4 Meld fravær:** `ReportAbsenceCubit` og `ReportAbsenceView` på `/ansatt/meld`:
  i morgen, i dag eller en dato, hele dagen, deler av dagen eller flere dager, timene
  fra timeplanen og beskjed til vikaren med advarsel.
- **10B.5 Kvittering:** `AbsenceCubit` og `AbsenceView` på `/ansatt/fravaer/:id`, med
  status per time, første utsending og «Jeg er frisk likevel, trekk meldingen».
- **10B.6 Push for ansatte:** enheten registreres også for ansatte, og «dekket» åpner
  Mine fravær.
- **10B.7 Beskjed til vikaren:** vises i forespørselen og i Mine oppdrag.
- **10B.8 Tester:** domene, data, alle tre cubitene, skjermene og app-tester for
  innlogging, melding, kvittering, push og utlogging.

**Steg 11A: Admin web, backend** er skrevet (decisions/0020). TypeScript er sjekket her
mot minnedatabasen; regeltestene krever ekte emulator.

- **11A.1 Regler:** `updateSchoolConfig` slår nødbryteren og fem filtre av og på, med
  begrunnelse og versjonssjekk. Hver versjon lagres i `schoolConfigs/{id}/versions`.
- **11A.2 Eirik skriver:** `planConfigChange` (hva som endres, og avslagene). Testene
  ligger klare.
- **11A.3 Nytt behov:** `createAbsence`, fravær meldt av admin for en ansatt, med
  kommentar bare for skolen.
- **11A.4 Vikarregisteret:** `upsertSubstitute`, `setSubstituteStatus` og
  `substituteFigures` (oppdrag siste 30 dager og ja‑andel).
- **11A.5 Innboks:** `closeAdminTask` for alt unntatt eskaleringer.
- **11A.6 Varselet om eskalering** peker til `admin.innhopp.no`.
- **11A.7 Rettelser fra `flutter analyze`:** doc‑kommentar i mobilappen og en ubrukt
  import i en test.
- **11A.8 Tester:** enhetstester, emulatortester for alle seks, regeltest for
  versjonsloggen, skjema og fixturer.

**Steg 11B: Admin web, dagens oversikt og eskalering** er skrevet (decisions/0021).
Dart‑koden er analysert her uten funn, domenetestene kjører grønt, og emulatortestene
er kjørt mot ekte Firestore‑emulator. Widgettestene i Flutter er ikke kjørt her.

- **11B.1 Tildel manuelt når som helst:** `assignManually` tar ventende, utsendte,
  eskalerte og internt løste oppdrag, lukker åpne tilbud og avviser `claimed`.
- **11B.2 Domene:** `AdminData` og `AdminActions`. Eirik skriver `overviewCounts`.
- **11B.3 Data:** `FirestoreAdminData` og `FirebaseAdminActions`, og fire indekser.
- **11B.4 Skall:** sidemeny med I dag og Eskaleringer, skuff under 1024 piksler.
- **11B.5 Dagens oversikt:** de fire tallene, tabellen med filter, aktivitet, innboks,
  forrige og neste dag, «Pause all utsending» og «Nytt behov».
- **11B.6 Eskalering:** kandidatene med «Tildel», ledige ansatte, hvem som er spurt,
  «Send bredere bølge» og «Løst internt».
- **11B.7 Tester:** regeltester for alle lister, emulatortester for tildeling før
  fristen, domene, data, cubiter, skjermer og app.

## Neste steg

1. Skriv `overviewCounts`, og kjør `flutter analyze` og testene i alle pakkene, og
   `npm test` og `npm run test:emulator:ci` i `functions`.
2. **Steg 11C:** vikarregisteret og reglene i admin web.

## Prøv selv i emulatoren

**Admin web (steg 11B):** seed på nytt, kjør `flutter run -d chrome` i `apps/admin_web`
og logg inn som Rita Rektorsen med `00000001`. Meld fravær som Eva i appen,
og se oppdraget dukke opp, gå ut og bli dekket eller eskalert.

**Lærerappen (steg 10B):** seed på nytt og logg inn som Eva Fjeld (`staff-5a`) med
`00000007`. Meld fravær for i morgen og se kvitteringen. Logg inn som
Kari i et annet vindu, si ja, og se at timen blir «Dekket» etter angrefristen.

**Meld fravær (steg 10A):** seed på nytt (`npm run seed`), siden oppdrag og fravær har
fått et nytt felt. Kall `reportAbsence` som Eva Fjeld (`staff-5a`) fra appen i 10B, eller
i en test. Svaret har oppdragene og når første forespørsel går ut. Bekreft oppdraget
(tikk etter at en vikar har sagt ja), og se meldingen `{absenceId}_covered_push`.

**Resten av vikarappen (steg 9B2):** logg inn som Kari (`00000101`).

1. Profil viser fag, dager, statistikk og politiattest fra seeden.
2. «Endre» under «Når jeg vil jobbe», slå av tirsdag og lagre. Dagen blir grå i
   profilen når Firestore har det.
3. «Sett meg utilgjengelig», velg «I morgen» og lagre. Perioden kommer i listen, og
   kan fjernes igjen.
4. «Se alt som er lagret om meg» viser alt `myData` gir.
5. Si ja til et tilbud. Det står som «Venter på bekreftelse» under Mine oppdrag til
   angrevinduet er over, og så «Bekreftet».

**Vikarappen om morgenen (steg 9B1):**

1. Gjør som i steg 8A under til tilbudene er sendt 06:30.
2. Start mobilappen mot emulatorene og logg inn som Kari (`00000101`). Velg torsdag
   19. november i ukestripen: oppdraget står som «Ledig nå» med nedtelling.
3. Trykk på raden og «Ja, jeg tar den». Raden blir «Ditt», og SMS-en til Kari sendes
   ikke, siden tilbudet er åpnet.
4. Knappene i pushen krever FCM og en ekte telefon, og prøves i steg 12.

**Eskalering (steg 8B):**

1. Gjør som under til tilbudene er sendt 06:30, og svar nei på ett av dem via lenken.
2. `npm run clock -- 2026-11-19T07:00` og `npm run tick`: oppdraget eskaleres. Se
   pakken i `escalations` og oppgaven i `adminTasks` i Emulator UI.
3. `npm run messages`: SMS til rektor og inspektøren (ingen av de ansatte har appen i
   emulatoren, så begge får SMS).
4. Handlingene får knapper i steg 11. Til da viser
   `src/services/escalation.emulator.test.ts` dem.

**Meldinger og svarlenken (steg 8A):**

1. Gjør som i steg 7 under til første bølge er kjørt kvelden før.
2. `npm run clock -- 2026-11-19T06:30` og `npm run tick`: tilbudene sendes. Ingen av
   Bjørkelia-vikarene har appen, så alle får SMS.
3. `npm run messages`: viser SMS-ene med lenke til svarsiden i functions-emulatoren.
   De står som `blocked`, fordi ingen numre er på hvitelisten (regel 7). Lenken
   virker likevel. Åpne den i nettleseren og trykk «Ja, jeg tar den».
4. `npm run clock -- +2m` og `npm run tick`: oppdraget er bekreftet.
5. Sett `dispatchEnabled` til `false` i `schoolConfigs/bjorkelia` for å se at ingenting
   sendes, eller `maxSmsPerDay` til 1 for å se taket og oppgaven i `adminTasks`.

**En morgen med tidsspoling (steg 7):**

1. `npm run emulators` og `npm run seed` som under.
2. Lag et fravær for Anne (se steg 5 under) med `reportedAt` en kveld.
3. `npm run clock -- 2026-11-18T21:30` for å stille klokka til kvelden før, og
   `npm run tick`. Oppdraget venter på batchvinduet.
4. `npm run clock -- +2m` og `npm run tick`: første bølge kjøres, fristen er 07:00.
5. `npm run clock -- 2026-11-19T06:35` og `npm run tick`: bølge 2.
6. `npm run clock -- 2026-11-19T07:00` og `npm run tick`: oppdraget eskaleres.
7. `npm run clock -- reset` for å stille klokka tilbake.


**Innlogging (steg 6):**

1. `cd functions; npm run emulators` og i et nytt vindu `npm run seed`.
2. Start mobilappen eller admin-web mot emulatorene og logg inn med et av
   Bjørkelia-numrene: Kari (vikar) `00000101`, Anne (lærer i 5A) `00000007`, rektor
   `00000001`. Norske numre trenger ikke +47.
3. Koden står under Authentication i Emulator UI (http://127.0.0.1:4000/auth) og i
   loggen til emulatoren.

**Fra fravær til oppdrag (steg 5):**

1. `cd functions; npm run emulators` og i et nytt vindu `npm run seed`.
2. I Emulator UI (http://127.0.0.1:4000), Firestore: lag et dokument i `absences`
   med alle feltene i `absence.schema.json`: `tenantId: "fjellvik"`,
   `schoolId: "bjorkelia"`, `staffId: "staff-5a"`, `startsAt` og `endsAt` som
   Timestamp rundt en torsdag, `comment: null`, `source: "staff"`,
   `status: "active"`, `reportedAt` (Timestamp) og `reportedBy: "staff-5a"`.
3. Triggeren lager oppdraget. Det ligger i `shifts` med seks timer i `lessons` og
   `status: "pending"`, og hendelsen ligger i `shifts/{id}/events`.
4. Logg inn som rektor i admin-web. `runMatchingNow` får knapp i admin-web i steg 11.
   Til da viser emulatortesten «feeds matching» i
   `src/services/absence.emulator.test.ts` resten.

## Kjente problemer

- **Dart-koden for steg 9A, 9B1, 9B2 og 10B er skrevet uten tilgang til Dart og
  Flutter.** Fra 11B analyseres Dart her, men widgettestene kjøres bare hos Eirik.
- Pushen «timene dine er dekket» sendes ikke i stilletiden, og kommer ikke senere.
- Vakten for regel 11 kan stoppe en uskyldig beskjed til vikaren, for eksempel med ordet
  «lege» om noe annet. Da må læreren skrive den om.
- Profilen viser andelen tilbud hun har sagt ja til, ikke svarandelen: statistikken
  teller ikke nei ennå (decisions/0017).
- Mine oppdrag leser alle tildelingene hennes, uten tidsgrense. Det må begrenses når
  historikken blir lang.
- Bekreftelse, bølger og utsending skjer med tikket, altså opptil ett minutt etter tiden.
- Varselet om eskalering nevner `admin.innhopp.no`, ikke den enkelte eskaleringen. Adressen
  er ikke bestemt før steg 12.
- Bekreftelsen til en vikar som er tildelt manuelt, sendes ikke i stilletiden.
- Interne alternativer bygger bare på timeplanen. Møter, inspeksjon og planleggingstid
  vet systemet ikke om.
- Oppgaven `delivery_failures` lages én gang per vikar. Er den lukket, kommer den ikke
  igjen før noen sletter den.
- Ingen SMS-leverandør ennå: SMS går til loggen også i ekte prosjekter til steg 12.
- En melding som blir stående `pending` etter et krasj, sendes ikke på nytt.
- Beskjed om at oppdraget er tatt eller avlyst, sendes ikke i stilletiden, og aldri
  hvis vikaren ikke har appen.
- Svarsiden har ingen grense for antall forsøk. Koden har omtrent 8 * 10^13 mulige
  verdier, så gjetting er håpløst, men en grense per IP bør vurderes før pilot.
- Push kan ikke testes ende til ende før det ekte prosjektet i steg 12. I emulatoren
  registreres en stand-in-enhet, og pushen går bare til loggen.
- Avslår vikaren varsler på telefonen, registreres ingen enhet, og hun får SMS.
- Figtree er ikke lagt inn ennå (google_fonts er ikke godkjent). Appene bruker
  plattformens skrift til fonten ligger som asset.
- På Android kan Firebase lese SMS-koden selv. Appen ber likevel om koden, så alle
  plattformer går samme vei.
- En innlogging uten claims (for eksempel avbrutt kobling) må logge inn på nytt.
- Ansatte på flere skoler melder fravær på den første skolen i `schoolIds`.
- Er appen åpen når alle timene blir dekket, vises ingen push. Statusen endres på
  skjermen.
- Tidskollisjon gjelder hele oppdraget, også fritimer mellom timene.
- Grensen på 14 dager for langtidsfravær er en konstant (`MAX_ABSENCE_DAYS`). Flyttes
  til `schoolConfigs` hvis skolene vil ha ulike grenser.
- Ingen skoleruteplan ennå: byggeren lager oppdrag også på fridager og i ferier hvis
  timeplanen gjelder.
- Fravær uten person (ledig stilling) gir ingen oppdrag, og admin kan ennå ikke legge inn
  oppdrag for hånd (decisions/0020).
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
