import type { AdminTask } from "../generated/types";

// What the system suggests an admin can do with a task (decisions/0010,
// principle 7). The options live in code, per kind, and are not stored on the
// task: they can be improved without migrating old tasks. The admin web app
// (step 11) shows them as buttons. For long_absence it also shows a ranked
// list of substitutes for the period, computed by the matching engine when
// the task is opened, so the list is never stale.

export type AdminTaskKind = AdminTask["kind"];

export interface SuggestedAction {
  /** Machine readable, stable: what the admin web app acts on. */
  action: string;
  /** Short title for the button. */
  title: string;
  /** One sentence on what happens. */
  description: string;
}

const SUGGESTIONS: Readonly<Record<AdminTaskKind, readonly SuggestedAction[]>> = {
  long_absence: [
    {
      action: "fixed_substitute",
      title: "Fast vikar for hele perioden",
      description: "Velg én vikar som dekker hele fraværet. Systemet viser hvem som kan dekke mest av perioden.",
    },
    {
      action: "day_by_day",
      title: "Ta det dag for dag",
      description: "Lag oppdrag for hver dag og la systemet finne vikarer som vanlig.",
    },
    {
      action: "internal",
      title: "Løs internt",
      description: "Kolleger dekker timene. Ingen vikar blir spurt.",
    },
  ],
  withdrawn_with_assignment: [
    {
      action: "keep",
      title: "La vikaren komme",
      description: "Vikaren kommer som avtalt og kan brukes til andre oppgaver på skolen.",
    },
    {
      action: "cancel",
      title: "Avlys oppdraget",
      description: "Vikaren får beskjed om at oppdraget er avlyst.",
    },
  ],
  ambiguous_login: [
    {
      action: "link_staff",
      title: "Logg inn som ansatt",
      description: "Personen får tilgang som ansatt. Vikarprofilen brukes ikke til innlogging.",
    },
    {
      action: "link_substitute",
      title: "Logg inn som vikar",
      description: "Personen får tilgang som vikar. Ansattprofilen brukes ikke til innlogging.",
    },
    {
      action: "fix_register",
      title: "Rett opp registeret",
      description: "Nummeret står feil på en av profilene. Rett nummeret, så kan personen logge inn.",
    },
  ],
  sms_cap_reached: [
    {
      action: "raise_cap",
      title: "Øk taket for i dag",
      description: "SMS-ene som venter, går ut ved neste minutt. Taket settes tilbake i morgen.",
    },
    {
      action: "keep_cap",
      title: "Behold taket",
      description: "Vikarer uten appen får ikke flere forespørsler i dag. Oppdragene eskaleres ved fristen som vanlig.",
    },
    {
      action: "pause_dispatch",
      title: "Stopp all utsending",
      description: "Slår av utsending for skolen til noen slår den på igjen. Bruk dette hvis du tror noe er galt.",
    },
  ],
  escalation: [
    {
      action: "assign_manually",
      title: "Tildel en vikar du har snakket med",
      description: "Velg en av forslagene, eller en annen vikar du har ringt. Politiattest og de andre harde kravene sjekkes som vanlig.",
    },
    {
      action: "send_new_wave",
      title: "Send en ny, bredere bølge",
      description: "Spør dobbelt så mange som sist, med ny frist. De som har sagt nei, blir ikke spurt igjen.",
    },
    {
      action: "resolve_internally",
      title: "Løst internt",
      description: "En ansatt tar timene, eller grupper slås sammen. Velg hvordan, så telles det riktig.",
    },
  ],
  delivery_failures: [
    {
      action: "check_number",
      title: "Sjekk telefonnummeret",
      description: "De siste SMS-ene til vikaren kom ikke fram. Ring vikaren og rett nummeret i profilen.",
    },
    {
      action: "pause_substitute",
      title: "Sett vikaren på pause",
      description: "Vikaren får ingen forespørsler før nummeret er rettet.",
    },
  ],
  message_blocked: [
    {
      action: "contact_substitute",
      title: "Kontakt vikaren selv",
      description: "Meldingen ble stoppet fordi den kunne inneholde personopplysninger. Ring eller skriv til vikaren selv.",
    },
    {
      action: "report_bug",
      title: "Meld fra om feilen",
      description: "Dette skal ikke skje. Gi beskjed til den som drifter Innhopp, så blir malen rettet.",
    },
  ],
};

export function suggestedActions(kind: AdminTaskKind): readonly SuggestedAction[] {
  return SUGGESTIONS[kind];
}
