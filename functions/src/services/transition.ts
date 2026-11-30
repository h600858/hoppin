import type { Firestore, Transaction } from "firebase-admin/firestore";
import { docRef, shiftEvents } from "../data/collections";
import { createDoc, type Doc, writeDoc } from "../data/docs";
import {
  type OfferChange,
  planOfferTransition,
  planShiftCreation,
  planShiftTransition,
  type ShiftChange,
  type ShiftCreation,
} from "../domain/transitions";
import type { Instant, Offer, Shift } from "../generated/types";

// Rule 4: the status of a shift changes here and nowhere else.
//
// Both helpers take the current document as the caller read it *in the same
// transaction*. That is what makes the check honest: if another transaction
// changed the shift after our read, Firestore aborts and retries ours, and
// the check runs again on the new status. Passing a document read outside the
// transaction would defeat that, so do not.
//
// Firestore wants all reads before the first write in a transaction, which is
// why the helpers take the document instead of reading it themselves.

/**
 * Changes the status of a shift and writes an event to shifts/{id}/events.
 * Throws IllegalTransitionError (and so aborts the transaction) for a change
 * the status machine does not allow.
 */
export function transitionShift(
  tx: Transaction,
  db: Firestore,
  current: Doc<Shift>,
  change: ShiftChange,
  now: Instant,
): Doc<Shift> {
  const { shift, event } = planShiftTransition(current.id, current.data, change, now);
  writeDoc(tx, "shift", docRef(db, "shift", current.id), shift);
  createDoc(tx, "shiftEvent", shiftEvents(db, current.id).doc(), event);
  return { id: current.id, data: shift };
}

/**
 * Creates a shift and its first event (null -> pending). Fails the
 * transaction if the shift already exists, so call it only for IDs the
 * transaction has read and found missing.
 */
export function createShift(
  tx: Transaction,
  db: Firestore,
  planned: Doc<Shift>,
  creation: ShiftCreation,
  now: Instant,
): void {
  const event = planShiftCreation(planned.id, planned.data, creation, now);
  createDoc(tx, "shift", docRef(db, "shift", planned.id), planned.data);
  createDoc(tx, "shiftEvent", shiftEvents(db, planned.id).doc(), event);
}

/** Changes the status of an offer. Same rules as transitionShift. */
export function transitionOffer(
  tx: Transaction,
  db: Firestore,
  current: Doc<Offer>,
  change: OfferChange,
): Doc<Offer> {
  const offer = planOfferTransition(current.id, current.data, change);
  writeDoc(tx, "offer", docRef(db, "offer", current.id), offer);
  return { id: current.id, data: offer };
}
