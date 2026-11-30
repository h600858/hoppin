import type { HardFilterName, ScoreComponents, Shift, Subject } from "../generated/types";
import { toLocal } from "./local_time";
import { lessonSubjectMatch } from "./score";
import type { Candidate } from "./types";

// Short reasons in Norwegian, built from the components with fixed
// templates (plan 7.7). No language model (rule 2). The engine never sees
// the name of the absent person or the absence comment, so nothing here can
// leak them (rule 11).
//
// Two audiences:
//   offerReasons: shown to the substitute with the offer. Only positive.
//   schoolReason: one sentence for the school in an escalation, with a
//                 caution when there is one ("..., men svarer sjelden ja på fredager").

const SUBJECT_NAMES: Record<Subject, string> = {
  norsk: "norsk",
  matematikk: "matematikk",
  engelsk: "engelsk",
  naturfag: "naturfag",
  samfunnsfag: "samfunnsfag",
  krle: "KRLE",
  kunst_og_handverk: "kunst og håndverk",
  musikk: "musikk",
  mat_og_helse: "mat og helse",
  kroppsoving: "kroppsøving",
  fremmedsprak: "fremmedspråk",
  valgfag: "valgfag",
  annet: "andre fag",
};

const WEEKDAY_PLURALS = ["mandager", "tirsdager", "onsdager", "torsdager", "fredager", "lørdager", "søndager"];

const COUNT_WORDS = ["null", "én", "to", "tre", "fire", "fem", "seks", "sju", "åtte", "ni", "ti", "elleve", "tolv"];

/** Why a hard filter excluded someone, for the admin view and escalations. */
export const EXCLUSION_TEXTS: Record<HardFilterName, string> = {
  police_certificate: "Mangler gyldig politiattest",
  inactive: "Er ikke aktiv i vikarlisten",
  role: "Har ikke rollen oppdraget krever",
  time_collision: "Er opptatt i tidsrommet",
  class_block: "Er sperret for klassen",
  working_time_limit: "Har nådd maks antall dager denne uken",
  formal_competence: "Mangler formell kompetanse i faget",
  already_asked: "Er allerede spurt om oppdraget",
  open_offer: "Har et ubesvart tilbud",
};

const MAX_REASONS = 3;

interface Reason {
  text: string;
  /** How much this part lifted the score: weight times component. */
  strength: number;
}

/** Times the substitute has had the class the last 365 days. */
function recentVisits(candidate: Candidate, schoolId: string, className: string, shiftDate: string): number {
  const visits = candidate.stats?.classVisits.find(
    (v) => v.schoolId === schoolId && v.className === className,
  );
  if (visits === undefined) {
    return 0;
  }
  const [year, month, day] = shiftDate.split("-");
  const yearAgo = `${Number(year) - 1}-${month}-${day}`;
  return visits.dates.filter((date) => date >= yearAgo && date < shiftDate).length;
}

/** The class on the shift the substitute has had most often, or null. */
function bestKnownClass(
  candidate: Candidate,
  shift: Shift,
  shiftDate: string,
): { className: string; visits: number } | null {
  let best: { className: string; visits: number } | null = null;
  for (const className of distinct(shift.lessons.map((l) => l.className))) {
    const visits = recentVisits(candidate, shift.schoolId, className, shiftDate);
    if (visits > 0 && (best === null || visits > best.visits)) {
      best = { className, visits };
    }
  }
  return best;
}

function times(count: number): string {
  const word = COUNT_WORDS[count] ?? String(count);
  return count === 1 ? `${word} gang` : `${word} ganger`;
}

/** Values in first-seen order, without null and without repeats. */
function distinct<T>(values: readonly (T | null)[]): T[] {
  const seen: T[] = [];
  for (const value of values) {
    if (value !== null && !seen.includes(value)) {
      seen.push(value);
    }
  }
  return seen;
}

/** "norsk", "norsk og matematikk", "norsk, matematikk og naturfag". Four or more: the first two and "flere fag". */
function listWords(words: readonly string[]): string {
  if (words.length > 3) {
    return `${words[0]}, ${words[1]} og flere fag`;
  }
  if (words.length <= 1) {
    return words[0] ?? "";
  }
  return `${words.slice(0, -1).join(", ")} og ${words[words.length - 1]}`;
}

/** " på 5. trinn", " på 5. og 6. trinn", or "" without grades. */
function gradePhrase(grades: readonly number[]): string {
  if (grades.length === 0) {
    return "";
  }
  return ` på ${listWords(grades.map((g) => `${g}.`))} trinn`;
}

/**
 * The subject reason, from the best match level found among the lessons:
 * teaches the subject on the grade, on other grades, or a related subject.
 * Lessons without a subject (SFO, duties) are left out.
 */
function subjectReason(candidate: Candidate, shift: Shift): string | null {
  const levels = shift.lessons
    .filter((lesson) => lesson.subject !== null)
    .map((lesson) => ({ lesson, level: lessonSubjectMatch(candidate.substitute, lesson) }));

  const full = levels.filter((l) => l.level === 1).map((l) => l.lesson);
  if (full.length > 0) {
    const subjects = distinct(full.map((l) => l.subject)).map((s) => SUBJECT_NAMES[s]);
    return `Underviser i ${listWords(subjects)}${gradePhrase(distinct(full.map((l) => l.grade)))}`;
  }
  const otherGrades = levels.filter((l) => l.level === 0.6).map((l) => l.lesson);
  if (otherGrades.length > 0) {
    const subjects = distinct(otherGrades.map((l) => l.subject)).map((s) => SUBJECT_NAMES[s]);
    return `Underviser i ${listWords(subjects)} på andre trinn`;
  }
  if (levels.some((l) => l.level === 0.4)) {
    return "Underviser i et beslektet fag";
  }
  return null;
}

function positiveReasons(
  candidate: Candidate,
  shift: Shift,
  components: ScoreComponents,
  timeZone: string,
): Reason[] {
  const reasons: Reason[] = [];
  const shiftDate = toLocal(shift.startsAt, timeZone).date;
  const weekday = toLocal(shift.startsAt, timeZone).weekday;

  const subject = subjectReason(candidate, shift);
  if (subject !== null) {
    reasons.push({ text: subject, strength: components.subjectMatch });
  }

  const known = bestKnownClass(candidate, shift, shiftDate);
  if (known !== null) {
    reasons.push({
      text: `Har hatt ${known.className} ${times(known.visits)} det siste året`,
      // Knowing the class is often what matters most for the lesson (plan 7.3).
      strength: 1 + components.classFamiliarity,
    });
  }

  if (candidate.stats !== null && components.acceptLikelihood >= 0.75) {
    reasons.push({
      text: `Sier ofte ja på ${WEEKDAY_PLURALS[weekday - 1]}`,
      strength: components.acceptLikelihood * 0.5,
    });
  }

  if (candidate.stats !== null && candidate.stats.assignmentsTotal > 0 && components.reliability >= 0.9) {
    reasons.push({ text: "Stabilt oppmøte", strength: components.reliability * 0.4 });
  }

  if (components.fairness >= 0.75) {
    reasons.push({ text: "Har hatt færre oppdrag enn ønsket i det siste", strength: components.fairness * 0.3 });
  }

  if (candidate.stats === null || candidate.stats.offersTotal < 10) {
    reasons.push({ text: "Ny i vikarlisten", strength: 0.1 });
  }

  // Strongest first. Ties keep the order above, so the result is stable.
  return reasons.sort((a, b) => b.strength - a.strength);
}

function caution(candidate: Candidate, shift: Shift, components: ScoreComponents, timeZone: string): string | null {
  const weekday = toLocal(shift.startsAt, timeZone).weekday;
  if (candidate.stats !== null && components.acceptLikelihood <= 0.3) {
    return `svarer sjelden ja på ${WEEKDAY_PLURALS[weekday - 1]}`;
  }
  const subjects = distinct(shift.lessons.map((l) => l.subject));
  if (subjects.length > 0 && components.subjectMatch <= 0.1) {
    return subjects.length === 1
      ? `underviser ikke i ${SUBJECT_NAMES[subjects[0]!]}`
      : "underviser ikke i fagene på oppdraget";
  }
  if (components.preferenceMatch < 0.5) {
    return "passer dårlig med det vikaren har oppgitt som ønsket tid og trinn";
  }
  return null;
}

/** Up to three short positive reasons, shown to the substitute with the offer. */
export function offerReasons(
  candidate: Candidate,
  shift: Shift,
  components: ScoreComponents,
  timeZone: string,
): string[] {
  return positiveReasons(candidate, shift, components, timeZone)
    .slice(0, MAX_REASONS)
    .map((reason) => reason.text);
}

/**
 * One sentence for the school, for example
 * "Har hatt 7B ni ganger det siste året, men svarer sjelden ja på fredager".
 * Excluded candidates get the text for their filter.
 */
export function schoolReason(
  candidate: Candidate,
  shift: Shift,
  evaluation: { excludedBy: HardFilterName | null; components: ScoreComponents | null },
  timeZone: string,
): string {
  if (evaluation.excludedBy !== null) {
    return EXCLUSION_TEXTS[evaluation.excludedBy];
  }
  if (evaluation.components === null) {
    return "Ikke vurdert";
  }
  const [best] = positiveReasons(candidate, shift, evaluation.components, timeZone);
  const warning = caution(candidate, shift, evaluation.components, timeZone);
  const start = best?.text ?? "Kvalifisert for oppdraget";
  return warning === null ? start : `${start}, men ${warning}`;
}
