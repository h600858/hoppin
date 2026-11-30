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
};

export function suggestedActions(kind: AdminTaskKind): readonly SuggestedAction[] {
  return SUGGESTIONS[kind];
}
