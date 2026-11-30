# Åpne spørsmål

Spørsmål som må avklares før eller underveis. Når et spørsmål er besvart: skriv svaret
og datoen, og lag et beslutningsnotat hvis det påvirker arkitekturen.

## Venter på skolen (intervju med rektor)

1. **Status «vil ha hjelp».** Skissene viser en status der en assistent ønskes, oppdraget
   er åpent for alle og det ikke er noen frist (skisse 01: «Åpent for alle · ingen
   frist»). Den finnes ikke i planen. Er det en egen oppdragstype, en egen status i
   statusmaskinen, eller et flagg på oppdraget? Påvirker matching og eskalering.
2. **Faktiske harde filtre, kompetansekrav og vekter.** Midlertidig regel for formell
   kompetanse (lærerutdanning og nivå 3 i faget på trinnet) ligger i
   `schoolConfigs.filters.formalCompetence`, se decisions/0008. Standardverdiene i CLAUDE.md er
   midlertidige. Plan vedlegg A (møte 2 og 3) er intervjuguiden.
3. **Importformat for timeplan og vikarliste.** Hva kan skolen eksportere, og i hvilket
   format (CSV, Excel, Visma)?

## Produkt og design

4. **Hva ser en vikar av skolens dag?** Skisse 01 viser alle dagens timer, også dekkede
   timer med navnet på en annen vikar («Vikar: Kari Nes»). Hvor mye skal en vikar se av
   andres oppdrag? Påvirker personvern og Firestore-reglene. *Foreløpig (decisions/0009):*
   det strengeste. Vikaren ser bare egne sendte tilbud, oppdrag med sendt tilbud eller
   tildeling, og egne data.
5. ~~**Innlogging i admin-web.**~~ Besvart 2026-11-30: telefon og kode som i
   mobilappen, se decisions/0011. E-post kan legges til senere.
6. **Svarsiden fra SMS-lenken.** Bør trolig være lett HTML fra Hosting eller en
   function, ikke Flutter Web, fordi Flutter Web er tungt å laste på mobildata tidlig
   om morgenen.

## Domene og algoritme

7. ~~**Kritisk hastegrad mot regel 3.**~~ Besvart 2026-11-20, se decisions/0008.
8. ~~**Statuser på tilbud (offers).**~~ Besvart 2026-11-18, se decisions/0007.

10. **Når en bekreftet vikar trekker seg.** Kontrakten sier `claimed -> cancelled`,
    men i praksis trekker folk seg oftest etter `confirmed` (syk samme morgen). Skal
    `confirmed -> cancelled` være lov, og skal oppdraget da fylles på nytt (tilbake til
    `offering`) i stedet for å ende som `cancelled`? Og kan et `escalated` oppdrag bli
    `withdrawn` hvis læreren blir frisk? Statusmaskinen følger kontrakten til dette er
    avklart. *Foreløpig (steg 5):* når et fravær trekkes, står oppdrag en vikar har
    tatt urørt, og admin får en oppgave (`withdrawn_with_assignment`) med forslagene
    «La vikaren komme» og «Avlys oppdraget».

11. **Kollisjon ved ja.** `claimShift` sjekker ikke om vikaren allerede har et annet
    oppdrag på samme tid. Matchingen unngår det, men et tilbud kan være laget før vikaren
    tok et annet. Skal ja da avvises, eller skal skolen få beskjed?
12. **Utilgjengelig hele dagen og åpne tilbud.** Når en vikar sier nei med
    «utilgjengelig hele dagen», står andre åpne tilbud samme dag fortsatt åpne. Skal de
    trekkes automatisk?

13. **Langtidsfravær.** Over 14 dager lages ingen oppdrag, bare en oppgave til admin
    med forslagene fast vikar, dag for dag eller løse internt. Er 14 dager riktig
    grense, og vil skolen at systemet dekker de første dagene mens admin bestemmer
    seg?
14. **Skolerute.** Byggeren kjenner ikke til fridager, planleggingsdager og ferier.
    Hvor kommer skoleruten fra (kommunen, Visma), og hvordan legges den inn?
15. **Dele et oppdrag.** Et oppdrag er hele dagen for én person. Hvor ofte deler
    skolen en dag på to vikarer, eller dekker noen timer internt? Avgjør hvor tidlig
    admin-web må kunne dele oppdrag og fjerne timer.

16. **Flere roller per person.** En assistent kan også ta vikartimer, og en vikar kan
    jobbe i to kommuner. Nå får én innlogging én rolle, og et nummer som finnes flere
    steder gir en oppgave til admin (`ambiguous_login`). Hvor vanlig er det, og skal
    én person kunne bytte mellom roller i appen? Spør rektor.

17. **Kritiske oppdrag i stilletiden.** Stilletiden gjelder nå også kritiske oppdrag
    (første utsending 06:30 selv om timen starter 06:45). Skolen kan slå på
    `quietHours.allowCritical`. Hva vil skolen ha, og bør det gjelde push men ikke SMS?
18. **Batchvindu.** 90 sekunder for rolig og normal, 30 for haster og 0 for kritisk er
    gjetninger. Hvor ofte melder flere seg syke samtidig om morgenen?

## Drift

9. **Region og runtime.** Sjekk før steg 12 at Firestore, Functions (2. gen), Cloud
   Scheduler og Cloud Tasks finnes i europe-north1, og om Node.js 24 fortsatt er
   forhåndsversjon (preview) i Cloud Functions (se decisions/0003).
