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
6. ~~**Svarsiden fra SMS-lenken.**~~ Besvart 2026-11-30: lett HTML fra functionen
   `answerPage`, se decisions/0013. Kan senere bli en omdirigering til et annet
   grensesnitt, så lenge funksjonaliteten er den samme.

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

19. **SMS-tekst og avsender.** Malen er «Vikar tor 19.11 kl 08:30-14:00, 5A
    norsk/matte, Bjørkelia skole. Svar: innhopp.no/s/…». Skjønner vikarene
    forkortelsene (matte, K&H, M&H, gym)? Avsendernavnet (for eksempel INNHOPP eller
    skolens navn) velges med leverandøren i steg 12.
20. **Valget «both».** En vikar som har valgt både push og SMS får nå push først og SMS
    etter to minutter, som alle andre med appen. Skal «both» heller bety begge med en
    gang?
21. **Beskjed når oppdraget er avlyst.** Vikarer som ble spurt, får push når
    oppdraget er tatt eller avlyst, men ikke i stilletiden og ikke på SMS. Holder det,
    eller vil skolen at også SMS-vikarer får vite det?
22. **Døgntaket.** `maxSmsPerDay` er 200 og teller alle SMS skolen har sendt siden
    midnatt. Hva er et fornuftig tak per skole, og hvem skal varsles når det nås:
    skolen, eller den som drifter Innhopp?

25. **Den nye bølgen.** En ny bølge fra eskaleringen spør dobbelt så mange som
    bølgetabellen sier, og spør på nytt dem som ikke svarte. Er det riktig bredde, og
    bør de som ikke svarte heller ringes?
26. **Interne alternativer.** Pakken foreslår ansatte som underviser den dagen, men
    ikke i timene. Er det nyttig for rektor, og hva mer bør med (sammenslåing av
    grupper, assistenter, vikarer fra andre skoler)?
27. **Hvem får varselet.** Alle i `escalationStaffIds` får push og SMS samtidig. Ønsker
    skolen heller én om gangen, eller ulike personer til ulike tider på dagen?
28. **Statistikk for eskaleringer.** Kategoriene for «løst internt» er
    `internal_staff`, `merged_groups` og `other_internal`. Holder det for det skolen og
    kommunen vil telle?

29. **Innsynet.** «Mine data» viser profilen (også klassesperrer med intern
    begrunnelse, slik plan 6.2 sier), statistikken, tilbudene, meldingene og hvorfor hun
    ikke ble spurt de siste 30 dagene. Er det nok for innsynsretten, og bør
    begrunnelsen for en klassesperre vises, eller bare at sperren finnes? Sjekk med
    personvernombudet.
30. **Utilgjengelig med oppdrag.** Setter vikaren seg utilgjengelig der hun har et
    oppdrag, røres ikke oppdraget, og appen ber henne ringe skolen. Bør skolen også få
    en oppgave i innboksen?

## Drift

23. **SMS-leverandør.** Sveve er anbefalt start (plan 8.2), men krever selskap, konto
    og databehandleravtale. Velges i steg 12. Gatewayen skrives da mot leverandørens
    API, med `parseDeliveryReport` for webhooken. Numre i `SMS_WHITELIST` og
    `SMS_WEBHOOK_KEY` settes for testprosjektet. Sjekk om leverandøren kan signere
    rapportene i stedet for en nøkkel i adressen.
24. ~~**Push med knapper.**~~ Besvart 2026-12-02: rene datameldinger på Android som
    appen viser med knapper, og knappene åpner appen (2a), se decisions/0016. iOS
    får knapper (kategori) i steg 12.
31. **Svar fra pushen uten å åpne appen (2b).** Ta opp igjen i piloten: trykker
    vikarene ja i pushen og blir irritert over at appen åpnes? Krever Firebase i
    bakgrunnsisolaten og et nytt varsel med resultatet.
32. ~~**Notat fra læreren.**~~ Besvart 2026-12-03: eget felt `substituteNote`, bare i
    appen, sjekket mot regel 11 når det meldes (decisions/0018).
33. **Svarandel i profilen.** Skisse 04 viser «Forespørsler jeg har svart på». Skal
    statistikkjobben telle svar (ja og nei), så profilen kan vise det, eller er «sagt
    ja til» det riktige tallet å vise vikaren?
34. **Innsyn som fil.** «Mine data» er en skjerm. Bør vikaren også kunne laste ned
    dataene som en fil (dataportabilitet)? Ta med til personvernombudet sammen med 29.
35. **Dekket i stilletiden.** Blir alle timene dekket mellom 21:00 og 06:30, får læreren
    ingen push. Skal den sendes når stilletiden er over, eller holder statusen i appen?
36. **Frisk midt på dagen.** Appen kan bare trekke hele fraværet. Skal læreren kunne
    korte det ned («jeg kommer etter lunsj»), eller ringer hun skolen da?
37. **Hvor langt fram.** Datovelgeren går 92 dager fram. Planlagt fravær (kurs,
    permisjon) meldes kanskje av skolen i stedet. Spør rektor.
38. **Ansatte på flere skoler.** Appen bruker første skole i `schoolIds`. Trenger noen
    ansatte å melde fravær ved to skoler samme dag?
39. **Fravær over 14 dager fra admin.** `createAbsence` avviser det som appen, og
    byggeren lager uansett ingen oppdrag for langtidsfravær. Hvordan vil rektor melde
    en sykemelding på seks uker: som flere perioder, eller trenger vi en egen vei?
40. **Pauset vikar med åpne tilbud.** Tilbud hun alt har fått, står til fristen. Skal
    pause også lukke dem?
41. **Adressen til admin web.** `admin.innhopp.no` er en plassholder i varselet. Bestemmes
    med domenet i steg 12.
42. **Tildelt manuelt, men vikaren hadde et tilbud.** Når admin tildeler et oppdrag som
    er sendt ut, forsvinner tilbudet fra appen til de andre uten melding. Er det nok,
    eller skal de få «oppdraget er dekket»?
43. **Flere administratorer samtidig.** To kan trykke «Tildel» på hver sin vikar. Den
    første vinner, den andre får «ikke åpent lenger». Holder det, eller trengs en lås
    med navn («Rita ser på denne»)?

9. **Region og runtime.** Sjekk før steg 12 at Firestore, Functions (2. gen), Cloud
   Scheduler og Cloud Tasks finnes i europe-north1, og om Node.js 24 fortsatt er
   forhåndsversjon (preview) i Cloud Functions (se decisions/0003).
