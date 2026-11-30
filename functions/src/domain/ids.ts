import { createHash } from "node:crypto";

// Deterministic document IDs (decisions/0009). When the same thing is written
// twice (a retried function, a double tap), it lands on the same document
// instead of making a copy. create() on an existing ID fails, which turns a
// silent duplicate into a visible error.
//
// The IDs are never parsed. Code always reads shiftId and substituteId from
// the fields, so an underscore inside an ID does no harm.

/** At most one offer per substitute per shift (the already_asked filter). */
export function offerId(shiftId: string, substituteId: string): string {
  return `${shiftId}_${substituteId}`;
}

/** One decision per shift per wave. Its existence is the guard against running a wave twice. */
export function decisionId(shiftId: string, wave: number): string {
  return `${shiftId}_${wave}`;
}

/** The assignment made from an offer shares the offer's ID. */
export function assignmentId(fromOfferId: string): string {
  return fromOfferId;
}

/** The unavailable period made by declining with utilgjengelig_hele_dagen. One per substitute per local date. */
export function dayOffId(substituteId: string, localDate: string): string {
  return `${substituteId}_${localDate}_day`;
}

/** All shifts in one matching run share runId: the start of the input hash, so a run can be found again from its input. */
export function runId(inputHash: string): string {
  return inputHash.slice(0, 20);
}

export function sha256(text: string): string {
  return createHash("sha256").update(text, "utf8").digest("hex");
}

/**
 * callResults/{id}. Hashing caller and key together means two users can
 * never collide, even with the same key, and the ID always has 64 characters.
 */
export function callResultId(callerId: string, idempotencyKey: string): string {
  return sha256(`${callerId}\n${idempotencyKey}`);
}

/** One shift per absence, local date and role (decisions/0010). */
export function shiftId(absenceId: string, localDate: string, role: string): string {
  return `${absenceId}_${localDate}_${role}`;
}

/** One task per situation: the absence or shift it is about, and the kind. */
export function adminTaskId(subjectId: string, kind: string): string {
  return `${subjectId}_${kind}`;
}
