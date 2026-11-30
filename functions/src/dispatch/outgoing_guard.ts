// Rule 11, checked on the finished text: an outgoing message never holds the
// reason for an absence, health information, the name of the person who is
// away, or student data (plan 10, taushetsplikt).
//
// The templates cannot put these in (texts.ts gets no such facts), so this
// check should never stop anything. It is the second lock: if a template is
// changed by mistake, or a school name or class name happens to carry
// something it should not, the message is stopped and an admin gets a task
// (message_blocked) instead of a substitute getting the text.
//
// Pure. The dispatcher passes the names and the comment it knows of for the
// absence behind the offer.

/**
 * Words that point to health or the reason for an absence. Whole words only,
 * so "Sykkylven skole" passes and "syk" does not.
 */
const SENSITIVE_WORDS: readonly RegExp[] = [
  /syk(e|t|dom|dommer|meldt|emeldt|melding|emelding|ehus|ehuset|ehjem)?/,
  /(tann)?lege(n|r|ne|time|timen|besøk)?/,
  /psykisk\w*/,
  /gravid\w*/,
  /svanger\w*/,
  /begravelse\w*/,
  /(omsorgs|velferds)?permisjon\w*/,
  /diagnose\w*/,
].map((word) => new RegExp(`(?<![\\p{L}\\p{N}])(${word.source})(?![\\p{L}\\p{N}])`, "iu"));

/** A comment shorter than this is not checked as a phrase. "Syk" is caught by the word list. */
const MIN_PHRASE_LENGTH = 6;

export interface GuardFacts {
  /** The full names of the people the message must never name: the absent staff member. */
  names: readonly string[];
  /** Free text that must never be repeated: the absence comment. */
  phrases: readonly (string | null)[];
}

export type GuardResult = { ok: true } | { ok: false; problem: "name" | "phrase" | "sensitive_word" };

function normalise(text: string): string {
  return text.toLocaleLowerCase("nb").replace(/\s+/g, " ").trim();
}

function containsWhole(text: string, needle: string): boolean {
  const escaped = needle.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  return new RegExp(`(?<![\\p{L}\\p{N}])${escaped}(?![\\p{L}\\p{N}])`, "u").test(text);
}

/**
 * Checks every text of one message (push title and body, or the SMS). The
 * result says what kind of problem, never the text itself, so it can be
 * logged without repeating what it found.
 */
export function checkOutgoing(texts: readonly string[], facts: GuardFacts): GuardResult {
  const all = normalise(texts.join(" \n "));
  for (const name of facts.names) {
    const n = normalise(name);
    if (n !== "" && containsWhole(all, n)) {
      return { ok: false, problem: "name" };
    }
  }
  for (const phrase of facts.phrases) {
    const p = phrase === null ? "" : normalise(phrase);
    if (p.length >= MIN_PHRASE_LENGTH && all.includes(p)) {
      return { ok: false, problem: "phrase" };
    }
  }
  if (SENSITIVE_WORDS.some((word) => word.test(all))) {
    return { ok: false, problem: "sensitive_word" };
  }
  return { ok: true };
}
