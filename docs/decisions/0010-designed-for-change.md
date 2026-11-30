---
status: godkjent
dato: 2026-11-30
---

# 0010. Bygd for endring

## Kontekst

Innhopp skal tilpasses hvordan skoler faktisk jobber, og det vet vi først når skolene
bruker systemet. Skjemaene og matchemotoren kommer til å endre seg. Målet er at en ny
regel eller en ny arbeidsmåte fra en skole skal bety en avgrenset endring, ikke at
store deler av systemet må skrives om.

Steg 5 var første gang dette ble satt på prøve: oppdrag gikk fra én klasse og ett fag
til en liste med timer (se under), og det berørte skjema, motor og apper.

## Beslutning

Disse prinsippene gjelder for alt vi bygger:

1. **Rene regler, tynn kant.** Alt som avgjør noe er rene funksjoner i
   `functions/src/domain/` og `functions/src/matching/`. Firestore, triggere og
   callables bare leser, spør reglene og skriver. En ny regel endrer en ren funksjon og
   testene dens, ikke infrastrukturen.
2. **Skolens valg er konfigurasjon, ikke kode.** Vekter, filtre, frister, angrefrist og
   tak ligger i `schoolConfigs` med versjon. Når en regel viser seg å variere mellom
   skoler, flyttes den inn i konfigurasjonen.
3. **Filtre og poengdeler er lister man legger til i.** Et nytt hardt filter eller en
   ny poengdel er en ny oppføring med egne tester, uten endringer i resten av motoren.
4. **Skjemaet er kontrakten.** En skjemaendring følger alltid samme oppskrift:
   skjema i `shared/schema/`, eksempeldata i `shared/fixtures/`, `npm run gen:types`,
   Dart-modell og test, og en migrering for data som finnes.
5. **Migreringer.** Før det finnes ekte data (steg 12) slettes emulatordata ved
   skjemaendring. Fra pilot er hver migrering et nummerert skript som kan kjøres to
   ganger uten skade, og som prøves på en kopi først. Rammeverket lages i steg 12.
6. **Versjon på alt som tar beslutninger.** `algorithmVersion` og `configVersion`
   lagres med hver beslutning, så motoren kan endres og gamle valg fortsatt forklares.
   Endrer motoren oppførsel, går `ALGORITHM_VERSION` opp.
7. **Én mekanisme for det som trenger et menneske.** Situasjoner systemet ikke skal
   avgjøre selv blir en oppgave i `adminTasks` med en `kind`. Nye situasjoner blir nye
   typer, ikke nye spesialtilfeller rundt omkring i koden.

**Oppdrag med timeliste.** Et oppdrag er det én vikar blir spurt om: én person som er
borte, én dato og én rolle. Innholdet er en liste med timer (`lessons`), hver med tid,
klasse, fag, trinn og rom. Matchemotoren vurderer vikaren mot alle timene: en sperre
på én klasse utelukker, formell kompetanse sjekkes per time, og fagtreff og
klassekjennskap er snitt vektet etter varighet. Senere kan admin dele et oppdrag eller
fjerne timer som løses internt, uten at modellen endres.

## Konsekvenser

- Endringer fra skolene lander som regel i én ren funksjon, én konfigurasjon eller én
  ny oppgavetype, med tester.
- Hver skjemaendring koster litt mer (Dart-modell, eksempeldata, migrering), men den
  er synlig og lik hver gang.
- Eskaleringer (`escalations`) kan bli en type i `adminTasks` når eskaleringen bygges
  i steg 8. Det avgjøres der.
