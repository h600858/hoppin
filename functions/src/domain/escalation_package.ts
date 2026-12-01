import type { EscalationAsked, EscalationSuggestion, Offer } from "../generated/types";

// The decision package for an escalation (plan 7.7): who was asked and what
// they answered, and the five best remaining candidates. Pure. The tick
// reads the offers and ranks the candidates with the matching engine, and
// services/escalation.ts writes what this returns.
//
// The rule from plan 7.7: the person who gets the escalation must never get
// "nobody answered". She gets the whole picture and a ranked list.

/** One offer on the shift, after the deadline closed the open ones. */
export interface AskedOffer {
  substituteId: string;
  wave: number;
  status: Offer["status"];
  sentAt: string | null;
  respondedAt: string | null;
}

/** One candidate the matching engine scored for the shift, best first. */
export interface RankedCandidate {
  substituteId: string;
  score: number;
  /** One sentence for the school, from schoolReason. */
  reason: string;
}

export interface EscalationInput {
  offers: readonly AskedOffer[];
  /** Scored candidates, best first. Those already asked are not in it. */
  ranked: readonly RankedCandidate[];
}

export interface EscalationPackage {
  asked: EscalationAsked[];
  suggestions: EscalationSuggestion[];
}

/** Plan 7.7: the top five. */
export const MAX_SUGGESTIONS = 5;

/** What an offer's status says about the answer. */
function answerOf(status: Offer["status"]): EscalationAsked["answer"] {
  if (status === "declined") return "declined";
  if (status === "undone") return "undone";
  return "no_answer";
}

export function buildEscalation(input: EscalationInput): EscalationPackage {
  const asked = input.offers.filter((offer) => offer.sentAt !== null).map((offer): EscalationAsked => ({
    substituteId: offer.substituteId,
    wave: offer.wave,
    sentAt: offer.sentAt!,
    answer: answerOf(offer.status),
    respondedAt: offer.respondedAt,
  }),
).sort((a, b) => Date.parse(a.sentAt) - Date.parse(b.sentAt) || a.wave - b.wave || (a.substituteId < b.substitutteId ? -1 : a.substituteIde > b.substituteId ? 1: 0),
);


const askedIds = new Set(input.offers.map((offer) => offer.substituteId));
const suggestions = input.ranked.filter((candidate) => !askedIds.has(candidate.substituteId))
.slice(0, MAX_SUGGESTIONS)
.map((candidate, index): EscalationSuggestion => ({
  substituteId: candidate.substituteId,
  rank: index + 1,
  score: candidate.score,
  reason: candidate.reason,
})); 

return { asked, suggestions };
}