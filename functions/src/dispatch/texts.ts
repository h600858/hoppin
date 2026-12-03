import type { Instant, Lesson, Role, Subject } from "../generated/types";
import { isoWeekday, localDateOf } from "../domain/local_day";
import { localMinutesOf } from "../domain/quiet_hours";
import { ADMIN_WEB_HOST } from "../config";
import { toGsm7 } from "./gsm7";

// The building blocks of every outgoing message, from fixed templates (rule 2,
// no language model). Pure, so each text is tested to the character.
//
// Rule 11 is kept here by construction: OfferTextFacts has no field for the
// absent person, the absence or a student, so no template can put them in a
// message. outgoing_guard.ts checks the finished text as well.
//
// The SMS itself is built in offer_sms.ts. Push texts are below.

/** What a message about an offer may say. Nothing else reaches the templates. */
export interface OfferTextFacts {
  schoolName: string;
  timeZone: string;
  role: Role;
  startsAt: Instant;
  endsAt: Instant;
  lessons: readonly Pick<Lesson, "className" | "subject">[];
}

/** The first word of the message, by role. */
export const ROLE_WORDS: Readonly<Record<Role, string>> = {
  laerer: "Vikar",
  assistent: "Assistentvikar",
  sfo: "SFO-vikar",
};

const WEEKDAYS = ["man", "tir", "ons", "tor", "fre", "lør", "søn"];

/** Short subject names for SMS, where every character counts. */
export const SMS_SUBJECTS: Readonly<Record<Subject, string>> = {
  norsk: "norsk",
  matematikk: "matte",
  engelsk: "engelsk",
  naturfag: "naturfag",
  samfunnsfag: "samfunn",
  krle: "KRLE",
  kunst_og_handverk: "K&H",
  musikk: "musikk",
  mat_og_helse: "M&H",
  kroppsoving: "gym",
  fremmedsprak: "språk",
  valgfag: "valgfag",
  annet: "annet",
};

/** Full subject names for push, where there is room. */
const PUSH_SUBJECTS: Readonly<Record<Subject, string>> = {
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

/** "tor 19.11", local date, no leading zeros, as in plan 8.3. */
export function shortDate(instant: Instant, timeZone: string): string {
  const date = localDateOf(instant, timeZone);
  const [, month, day] = date.split("-").map(Number) as [number, number, number];
  return `${WEEKDAYS[isoWeekday(date) - 1]} ${day}.${month}`;
}

/** "08:30", local time. */
export function clockTime(instant: Instant, timeZone: string): string {
  const minutes = localMinutesOf(instant, timeZone);
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${pad(Math.floor(minutes / 60))}:${pad(minutes % 60)}`;
}

function distinct<T>(values: readonly (T | null)[]): T[] {
  const seen: T[] = [];
  for (const value of values) {
    if (value !== null && !seen.includes(value)) {
      seen.push(value);
    }
  }
  return seen;
}

/** The classes in lesson order, each once: ["5A", "5B"]. Lessons without a class are left out. */
export function classNames(lessons: OfferTextFacts["lessons"]): string[] {
  return distinct(lessons.map((l) => l.className));
}

/** The short subject names in lesson order, each once: ["norsk", "matte"]. */
export function smsSubjects(lessons: OfferTextFacts["lessons"]): string[] {
  return distinct(lessons.map((l) => l.subject)).map((s) => SMS_SUBJECTS[s]);
}

/** "norsk", "norsk og matematikk", "norsk, matematikk og naturfag". */
function listWords(words: readonly string[]): string {
  if (words.length <= 1) {
    return words[0] ?? "";
  }
  return `${words.slice(0, -1).join(", ")} og ${words[words.length - 1]}`;
}

// ---------------------------------------------------------------------------
// Push

export interface PushText {
  title: string;
  body: string;
}

/**
 * The push that asks: "Vikar tor 19.11 kl 08:30–14:00" and
 * "5A norsk og matematikk, Bjørkelia skole. Først til mølla."
 * The buttons («Ja, jeg tar den», «Kan ikke») live in the app (step 9).
 */
export function offerPush(facts: OfferTextFacts): PushText {
  const { timeZone } = facts;
  const title = `${ROLE_WORDS[facts.role]} ${shortDate(facts.startsAt, timeZone)} kl ${clockTime(facts.startsAt, timeZone)}–${clockTime(facts.endsAt, timeZone)}`;
  const subjects = listWords(distinct(facts.lessons.map((l) => l.subject)).map((s) => PUSH_SUBJECTS[s]));
  const what = [classNames(facts.lessons).join("/"), subjects].filter((p) => p !== "").join(" ");
  const where = what === "" ? facts.schoolName : `${what}, ${facts.schoolName}`;
  return { title, body: `${where}. Først til mølla.` };
}

/** Why an offer closed before the substitute answered. */
export type ClosedReason = "taken" | "cancelled";

/**
 * Push only, never SMS (plan 8.1 step 5). No reason is given for a
 * cancellation, only that the school no longer needs a substitute.
 */
export function offerClosedPush(facts: Pick<OfferTextFacts, "startsAt" | "timeZone">, reason: ClosedReason): PushText {
  const day = shortDate(facts.startsAt, facts.timeZone);
  return reason === "taken"
    ? { title: `Oppdraget ${day} er tatt`, body: "En annen vikar rakk det først. Takk likevel!" }
    : { title: `Oppdraget ${day} er avlyst`, body: "Skolen trenger ikke vikar likevel. Takk for at du var klar!" };
}

// ---------------------------------------------------------------------------
// Escalation and manual assignment (step 8B)

/** What the shift is, short: the classes, or the role when there are none. */
function shortWhat(facts: Pick<OfferTextFacts, "role" | "lessons">): string {
  const classes = classNames(facts.lessons).join("/");
  return classes !== "" ? classes : ROLE_LABELS[facts.role];
}

const ROLE_LABELS: Readonly<Record<Role, string>> = { laerer: "undervisning", assistent: "assistent", sfo: "SFO" };

/** "vikar", "assistentvikar", "SFO-vikar", in the middle of a sentence. */
const ROLE_NOUNS: Readonly<Record<Role, string>> = { laerer: "vikar", assistent: "assistentvikar", sfo: "SFO-vikar" };

export interface EscalationCounts {
  /** Substitutes who got the offer. */
  asked: number;
  /** Suggestions in the package. */
  suggestions: number;
}

/** Ends with where to go: admin web, with the package at the top (step 11A). */
function waitingLine(counts: EscalationCounts): string {
  const asked = `${counts.asked} spurt, ingen ja.`;
  return counts.suggestions > 0
    ? `${asked} ${counts.suggestions} forslag på ${ADMIN_WEB_HOST}`
    : `${asked} Ingen flere kandidater. Se ${ADMIN_WEB_HOST}`;
}

/**
 * The push to the admins when the deadline has passed (plan 7.7):
 * "Ingen vikar ennå: 5A tor 19.11" and "08:30–14:00. 3 spurt, ingen ja.
 * 5 forslag på admin.innhopp.no" Never who is away (rule 11).
 */
export function escalationPush(facts: OfferTextFacts, counts: EscalationCounts): PushText {
  const { timeZone } = facts;
  return {
    title: `Ingen vikar ennå: ${shortWhat(facts)} ${shortDate(facts.startsAt, timeZone)}`,
    body: `${clockTime(facts.startsAt, timeZone)}–${clockTime(facts.endsAt, timeZone)}. ${waitingLine(counts)}`,
  };
}

/** The same as SMS, in GSM-7. */
export function escalationSms(facts: OfferTextFacts, counts: EscalationCounts): string {
  const { timeZone } = facts;
  return toGsm7(
    `Innhopp: ingen vikar ennå for ${shortWhat(facts)} ${shortDate(facts.startsAt, timeZone)} kl ${clockTime(facts.startsAt, timeZone)}-${clockTime(facts.endsAt, timeZone)}. ${waitingLine(counts)}`,
  );
}

/** To the substitute an admin assigned: a confirmation of what they agreed on the phone. */
export function assignedPush(facts: OfferTextFacts): PushText {
  const { timeZone } = facts;
  return {
    title: `Du er satt opp som ${ROLE_NOUNS[facts.role]}`,
    body: `${shortDate(facts.startsAt, timeZone)} kl ${clockTime(facts.startsAt, timeZone)}–${clockTime(facts.endsAt, timeZone)}, ${shortWhat(facts)}, ${facts.schoolName}.`,
  };
}

export function assignedSms(facts: OfferTextFacts): string {
  const { timeZone } = facts;
  return toGsm7(
    `Du er satt opp som ${ROLE_NOUNS[facts.role]} ${shortDate(facts.startsAt, timeZone)} kl ${clockTime(facts.startsAt, timeZone)}-${clockTime(facts.endsAt, timeZone)}, ${shortWhat(facts)}, ${facts.schoolName}. Ta kontakt med skolen om noe ikke stemmer.`,
  );
}

// ---------------------------------------------------------------------------
// To the person who is away (step 10A)

/**
 * Every lesson of the absence has a substitute. Push only. No names and
 * nothing about the absence: only the days, from the first shift to the last.
 */
export function coveredPush(facts: { firstStartsAt: Instant; lastStartsAt: Instant; timeZone: string }): PushText {
  const first = shortDate(facts.firstStartsAt, facts.timeZone);
  const last = shortDate(facts.lastStartsAt, facts.timeZone);
  const days = first === last ? first : `${first} til ${last}`;
  return { title: "Timene dine er dekket", body: `Alle timene dine ${days} har vikar.` };
}
