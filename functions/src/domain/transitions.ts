import type { Instant, Offer, Shift, ShiftEvent } from "../generated/types";
import { canTransitionOffer, type OfferStatus } from "./offer_status";
import { canTransitionShift, type ShiftStatus } from "./shift_status";

// The pure half of rule 4. These functions decide what a status change does
// to a document, without touching Firestore. services/transition.ts is the
// other half: it calls them inside a transaction and writes the result.
// Keeping the decision pure means every rule here is unit tested in
// milliseconds, and the Firestore half stays a few lines long.

export class IllegalTransitionError extends Error {
  constructor(
    readonly kind: "shift" | "offer",
    readonly id: string,
    readonly from: string,
    readonly to: string,
  ) {
    super(`Illegal ${kind} transition for ${id}: ${from} -> ${to}`);
    this.name = "IllegalTransitionError";
  }
}

/** One status change of a shift, and who caused it. */
export interface ShiftChange {
  to: ShiftStatus;
  actor: ShiftEvent["actor"];
  /** Null when the system did it. */
  actorId: string | null;
  offerId: string | null;
  /** Short machine readable cause: claim, undo, confirm, matching. */
  cause: string;
  /**
   * The only other fields that may change together with the status. Everything
   * else on a shift (time, class, subject) is fixed once the shift exists.
   */
  set?: Partial<Pick<Shift, "deadlineAt" | "assignedSubstituteId" | "assignedAt">>;
}

export interface PlannedShiftTransition {
  shift: Shift;
  event: ShiftEvent;
}

export function planShiftTransition(
  shiftId: string,
  current: Shift,
  change: ShiftChange,
  now: Instant,
): PlannedShiftTransition {
  if (!canTransitionShift(current.status, change.to)) {
    throw new IllegalTransitionError("shift", shiftId, current.status, change.to);
  }
  const shift: Shift = { ...current, ...change.set, status: change.to };
  const event: ShiftEvent = {
    tenantId: current.tenantId,
    schoolId: current.schoolId,
    shiftId,
    from: current.status,
    to: change.to,
    at: now,
    actor: change.actor,
    actorId: change.actorId,
    offerId: change.offerId,
    cause: change.cause,
  };
  return { shift, event };
}

/** Who made a new shift and why. A new shift always starts as pending. */
export interface ShiftCreation {
  actor: ShiftEvent["actor"];
  actorId: string | null;
  /** Short machine readable cause: absence_reported, added_by_admin. */
  cause: string;
}

/**
 * The first event of a shift: from null to pending. Throws for a shift that
 * does not start as pending, so every shift enters the status machine at the
 * same place.
 */
export function planShiftCreation(
  shiftId: string,
  shift: Shift,
  creation: ShiftCreation,
  now: Instant,
): ShiftEvent {
  if (shift.status !== "pending") {
    throw new IllegalTransitionError("shift", shiftId, "(new)", shift.status);
  }
  return {
    tenantId: shift.tenantId,
    schoolId: shift.schoolId,
    shiftId,
    from: null,
    to: "pending",
    at: now,
    actor: creation.actor,
    actorId: creation.actorId,
    offerId: null,
    cause: creation.cause,
  };
}

/** One status change of an offer. Offers have no event log: the shift's events and the offer's own times tell the story. */
export interface OfferChange {
  to: OfferStatus;
  set?: Partial<Pick<Offer, "sentAt" | "respondedAt" | "channel">>;
}

export function planOfferTransition(offerId: string, current: Offer, change: OfferChange): Offer {
  if (!canTransitionOffer(current.status, change.to)) {
    throw new IllegalTransitionError("offer", offerId, current.status, change.to);
  }
  return { ...current, ...change.set, status: change.to };
}
