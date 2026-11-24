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
5. **Innlogging i admin-web.** Telefonnummer som i mobilappen, eller e-post?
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
    avklart.

11. **Kollisjon ved ja.** `claimShift` sjekker ikke om vikaren allerede har et annet
    oppdrag på samme tid. Matchingen unngår det, men et tilbud kan være laget før vikaren
    tok et annet. Skal ja da avvises, eller skal skolen få beskjed?
12. **Utilgjengelig hele dagen og åpne tilbud.** Når en vikar sier nei med
    «utilgjengelig hele dagen», står andre åpne tilbud samme dag fortsatt åpne. Skal de
    trekkes automatisk?

## Drift

9. **Region og runtime.** Sjekk før steg 12 at Firestore, Functions (2. gen), Cloud
   Scheduler og Cloud Tasks finnes i europe-north1, og om Node.js 24 fortsatt er
   forhåndsversjon (preview) i Cloud Functions (se decisions/0003).
