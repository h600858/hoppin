import type { ClaimShiftRejected, Instant, Offer, Shift } from "../generated/types";

// What happens when a substitute answers an offer: yes (claim), undo, no
// (decline), and the system confirming a claim when the undo window is over.
//
// These functions only decide. services/answers.ts reads the documents in a
// transaction, asks these functions, and writes what they decided. So every
// rule below is tested in milliseconds, and the transaction code stays short
// enough to see that it is right.
//
// Times are ISO strings. The undo window is from the school's configuration
// (undoWindowSeconds, 60 by default), counted from when the substitute said yes.

export interface AnswerFacts {
  /** Null when the offer does not exist. */
  offer: Offer | null;
  /** Null when the shift does not exist (or was not read). */
  shift: Shift | null;
  /** The substitute calling. Null for the system (confirm). */
  substituteId: string | null;
  now: Instant;
  undoWindowSeconds: number;
}

export function undoUntil(respondedAt: Instant, undoWindowSeconds: number): Instant {
  return new Date(Date.parse(respondedAt) + undoWindowSeconds * 1000).toISOString();
}

function isMine(facts: AnswerFacts): facts is AnswerFacts & { offer: Offer } {
  return facts.offer !== null && facts.offer.substituteId === facts.substituteId;
}

// ---------------------------------------------------------------------------
// claimShift: yes

export type ClaimDecision =
  /** Offer accepted, shift claimed. */
  | { kind: "accept"; undoUntil: Instant }
  /** The same substitute already has it, for example after a double tap with a new key. Nothing to write. */
  | { kind: "already_yours"; undoUntil: Instant }
  /** The offer ran out before the answer came: mark it expired. */
  | { kind: "expire" }
  /** No. Nothing to write. */
  | { kind: "reject"; reason: ClaimShiftRejected["reason"] };

/** Statuses where someone already has the shift. */
const TAKEN: readonly Shift["status"][] = ["claimed", "confirmed", "completed", "manually_assigned"];

export function decideClaim(facts: AnswerFacts): ClaimDecision {
  // Someone else's offer and a missing offer look the same, so the answer
  // never tells whether an offer ID exists.
  if (!isMine(facts)) {
    return { kind: "reject", reason: "ikke_din" };
  }
  const { offer, shift, now } = facts;
  if (shift === null) {
    return { kind: "reject", reason: "utloept" };
  }

  if (offer.status === "accepted") {
    const mineStill =
      shift.assignedSubstituteId === offer.substituteId && (shift.status === "claimed" || shift.status === "confirmed");
    return mineStill
      ? { kind: "already_yours", undoUntil: undoUntil(offer.respondedAt ?? now, facts.undoWindowSeconds) }
      : { kind: "reject", reason: "utloept" };
  }
  if (offer.status === "superseded") {
    return { kind: "reject", reason: "allerede_tatt" };
  }
  // queued (not sent yet), declined, expired, withdrawn, undone: not open.
  // After undone the substitute is not asked again (decisions/0007).
  if (offer.status !== "sent") {
    return { kind: "reject", reason: "utloept" };
  }
  // The server's clock decides, never the phone's (plan 7.6).
  if (Date.parse(now) >= Date.parse(offer.expiresAt)) {
    return { kind: "expire" };
  }
  // The line that makes first come first served correct (rule 5): only a
  // shift that is still offering can be claimed. The transaction guarantees
  // that this status is the latest.
  if (shift.status !== "offering") {
    return { kind: "reject", reason: TAKEN.includes(shift.status) ? "allerede_tatt" : "utloept" };
  }
  return { kind: "accept", undoUntil: undoUntil(now, facts.undoWindowSeconds) };
}

// ---------------------------------------------------------------------------
// undoClaim: changed my mind within the undo window

export type UndoDecision =
  | { kind: "undo" }
  /** Already undone, for example a double tap. Answer ok without writing. */
  | { kind: "already_undone" }
  | { kind: "refuse"; why: "not_yours" | "not_accepted" | "not_claimed" | "too_late" };

export function decideUndo(facts: AnswerFacts): UndoDecision {
  if (!isMine(facts)) {
    return { kind: "refuse", why: "not_yours" };
  }
  const { offer, shift, now } = facts;
  if (offer.status === "undone") {
    return { kind: "already_undone" };
  }
  if (offer.status !== "accepted" || offer.respondedAt === null) {
    return { kind: "refuse", why: "not_accepted" };
  }
  if (shift === null || shift.status !== "claimed" || shift.assignedSubstituteId !== offer.substituteId) {
    return { kind: "refuse", why: "not_claimed" };
  }
  if (Date.parse(now) >= Date.parse(undoUntil(offer.respondedAt, facts.undoWindowSeconds))) {
    return { kind: "refuse", why: "too_late" };
  }
  return { kind: "undo" };
}

// ---------------------------------------------------------------------------
// confirmClaim: the undo window is over, the shift is locked

export type ConfirmDecision =
  | { kind: "confirm" }
  | { kind: "already_confirmed" }
  /** Called before the undo window ended. Try again later. */
  | { kind: "too_early"; undoUntil: Instant }
  /** The claim is gone (undone, or the shift moved on). Nothing to confirm. */
  | { kind: "not_claimed" };

export function decideConfirm(facts: AnswerFacts): ConfirmDecision {
  const { offer, shift, now } = facts;
  if (offer === null || shift === null || offer.status !== "accepted" || offer.respondedAt === null) {
    return { kind: "not_claimed" };
  }
  if (shift.assignedSubstituteId !== offer.substituteId) {
    return { kind: "not_claimed" };
  }
  if (shift.status === "confirmed") {
    return { kind: "already_confirmed" };
  }
  if (shift.status !== "claimed") {
    return { kind: "not_claimed" };
  }
  const until = undoUntil(offer.respondedAt, facts.undoWindowSeconds);
  if (Date.parse(now) < Date.parse(until)) {
    return { kind: "too_early", undoUntil: until };
  }
  return { kind: "confirm" };
}

// ---------------------------------------------------------------------------
// declineOffer: no

export type DeclineDecision =
  | { kind: "decline" }
  /** The offer is closed already (declined, expired, taken, withdrawn). Saying no again is harmless. */
  | { kind: "nothing_to_do" }
  | { kind: "refuse"; why: "not_yours" | "accepted" };

export function decideDecline(facts: Pick<AnswerFacts, "offer" | "substituteId">): DeclineDecision {
  const { offer } = facts;
  if (offer === null || offer.substituteId !== facts.substituteId) {
    return { kind: "refuse", why: "not_yours" };
  }
  if (offer.status === "sent") {
    return { kind: "decline" };
  }
  // A yes cannot be turned into a no. Within the window that is undo, after it
  // the substitute withdraws from the assignment (open-questions 10).
  if (offer.status === "accepted") {
    return { kind: "refuse", why: "accepted" };
  }
  return { kind: "nothing_to_do" };
}
