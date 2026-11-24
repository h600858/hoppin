import type { DocumentReference, Firestore, Transaction } from "firebase-admin/firestore";
import { collection, docRef } from "../data/collections";
import { createDoc, type Doc, readDoc, readQuery, writeDoc } from "../data/docs";
import {
  type AnswerFacts,
  type ConfirmDecision,
  decideClaim,
  decideConfirm,
  decideDecline,
  decideUndo,
  type DeclineDecision,
} from "../domain/answer_rules";
import type { Clock } from "../domain/clock";
import { assignmentId, callResultId, dayOffId } from "../domain/ids";
import { localDayBounds } from "../domain/local_day";
import type {
  Availability,
  ClaimShiftRequest,
  ClaimShiftResponse,
  DeclineOfferRequest,
  Offer,
  Shift,
} from "../generated/types";
import { transitionOffer, transitionShift } from "./transition";

// The substitute's answers, each in one Firestore transaction (rule 5):
//
//   claimShift    yes. First come first served, idempotent with a key.
//   undoClaim     changed my mind, within the undo window.
//   declineOffer  no, optionally "not available all day".
//   confirmClaim  the system locks the claim when the undo window is over.
//
// Pattern in every function:
//   1. read everything the decision needs, in the transaction
//   2. ask the pure rules in domain/answer_rules.ts
//   3. write what they decided
// The clock is read inside the transaction, so a retried attempt uses the
// time of that attempt and not of the first one.

export interface AnswerDeps {
  db: Firestore;
  clock: Clock;
}

/** The substitute calling, from the auth claims. */
export interface SubstituteCaller {
  tenantId: string;
  substituteId: string;
}

/** Retries before Firestore gives up under contention. 20 substitutes at once needs more than the default 5. */
const MAX_ATTEMPTS = 10;

/** Used if the configuration is missing, which only happens with broken data. Plan 7.6. */
const DEFAULT_UNDO_WINDOW_SECONDS = 60;

interface Loaded {
  offer: Doc<Offer> | null;
  shift: Doc<Shift> | null;
  facts: AnswerFacts;
}

/**
 * Reads the offer, and if it belongs to the caller (or the caller is the
 * system) its shift and the school's undo window. Someone else's offer is
 * treated as missing, so nothing about it is read.
 */
async function load(
  tx: Transaction,
  db: Firestore,
  offerId: string,
  substituteId: string | null,
  now: string,
): Promise<Loaded> {
  const found = await readDoc("offer", docRef(db, "offer", offerId), tx);
  const offer = found !== null && (substituteId === null || found.data.substituteId === substituteId) ? found : null;
  const shift = offer && (await readDoc("shift", docRef(db, "shift", offer.data.shiftId), tx));
  const config = offer && (await readDoc("schoolConfig", docRef(db, "schoolConfig", offer.data.schoolId), tx));
  return {
    offer,
    shift,
    facts: {
      offer: offer?.data ?? null,
      shift: shift?.data ?? null,
      substituteId,
      now,
      undoWindowSeconds: config?.data.undoWindowSeconds ?? DEFAULT_UNDO_WINDOW_SECONDS,
    },
  };
}

// ---------------------------------------------------------------------------

export class IdempotencyKeyReusedError extends Error {
  constructor() {
    super("The idempotency key was used for another offer");
    this.name = "IdempotencyKeyReusedError";
  }
}

export async function claimShift(
  deps: AnswerDeps,
  caller: SubstituteCaller,
  request: ClaimShiftRequest,
): Promise<ClaimShiftResponse> {
  const { db, clock } = deps;
  const resultRef = docRef(db, "callResult", callResultId(caller.substituteId, request.idempotencyKey));

  return db.runTransaction(
    async (tx) => {
      const now = clock.now().toISOString();

      // Same key as before: the same answer, with no side effects (plan 7.6).
      const stored = await readDoc("callResult", resultRef, tx);
      if (stored !== null) {
        if (stored.data.offerId !== request.offerId) {
          throw new IdempotencyKeyReusedError();
        }
        return stored.data.response;
      }

      const { offer, shift, facts } = await load(tx, db, request.offerId, caller.substituteId, now);
      const decision = decideClaim(facts);

      let response: ClaimShiftResponse;
      switch (decision.kind) {
        case "accept":
          transitionShift(
            tx,
            db,
            shift!,
            {
              to: "claimed",
              actor: "substitute",
              actorId: caller.substituteId,
              offerId: offer!.id,
              cause: "claim",
              set: { assignedSubstituteId: caller.substituteId, assignedAt: now },
            },
            now,
          );
          transitionOffer(tx, db, offer!, { to: "accepted", set: { respondedAt: now } });
          response = { ok: true, undoUntil: decision.undoUntil };
          break;
        case "already_yours":
          response = { ok: true, undoUntil: decision.undoUntil };
          break;
        case "expire":
          transitionOffer(tx, db, offer!, { to: "expired" });
          response = { ok: false, reason: "utloept" };
          break;
        case "reject":
          response = { ok: false, reason: decision.reason };
          break;
      }

      writeDoc(tx, "callResult", resultRef, {
        tenantId: caller.tenantId,
        callable: "claimShift",
        callerId: caller.substituteId,
        offerId: request.offerId,
        response,
        createdAt: now,
      });
      return response;
    },
    { maxAttempts: MAX_ATTEMPTS },
  );
}

// ---------------------------------------------------------------------------

/** True when the claim was undone (or already was). */
export async function undoClaim(deps: AnswerDeps, caller: SubstituteCaller, offerId: string): Promise<boolean> {
  const { db, clock } = deps;
  return db.runTransaction(
    async (tx) => {
      const now = clock.now().toISOString();
      const { offer, shift, facts } = await load(tx, db, offerId, caller.substituteId, now);
      const decision = decideUndo(facts);
      if (decision.kind !== "undo") {
        return decision.kind === "already_undone";
      }
      // Back to offering, so the others who were asked can still say yes.
      transitionShift(
        tx,
        db,
        shift!,
        {
          to: "offering",
          actor: "substitute",
          actorId: caller.substituteId,
          offerId: offer!.id,
          cause: "undo",
          set: { assignedSubstituteId: null, assignedAt: null },
        },
        now,
      );
      transitionOffer(tx, db, offer!, { to: "undone" });
      return true;
    },
    { maxAttempts: MAX_ATTEMPTS },
  );
}

// ---------------------------------------------------------------------------

/**
 * Locks a claim when the undo window is over: the shift is confirmed, the
 * assignment is created, and every other open offer on the shift is closed
 * (sent ones superseded, queued ones withdrawn). Step 7 schedules this to run
 * at undoUntil; until then tests call it directly. Safe to call twice.
 */
export async function confirmClaim(deps: AnswerDeps, offerId: string): Promise<ConfirmDecision> {
  const { db, clock } = deps;
  return db.runTransaction(
    async (tx) => {
      const now = clock.now().toISOString();
      const { offer, shift, facts } = await load(tx, db, offerId, null, now);
      const decision = decideConfirm(facts);
      if (decision.kind !== "confirm") {
        return decision;
      }
      const others = await readQuery(
        "offer",
        collection(db, "offer").where("shiftId", "==", offer!.data.shiftId).where("status", "in", ["queued", "sent"]),
        tx,
      );

      transitionShift(
        tx,
        db,
        shift!,
        { to: "confirmed", actor: "system", actorId: null, offerId: offer!.id, cause: "confirm" },
        now,
      );
      createDoc(tx, "assignment", docRef(db, "assignment", assignmentId(offer!.id)), {
        tenantId: shift!.data.tenantId,
        schoolId: shift!.data.schoolId,
        shiftId: shift!.id,
        substituteId: offer!.data.substituteId,
        offerId: offer!.id,
        source: "offer",
        startsAt: shift!.data.startsAt,
        endsAt: shift!.data.endsAt,
        confirmedAt: now,
        cancelledAt: null,
        attended: null,
        feedback: null,
      });
      for (const other of others) {
        transitionOffer(tx, db, other, { to: other.data.status === "sent" ? "superseded" : "withdrawn" });
      }
      return decision;
    },
    { maxAttempts: MAX_ATTEMPTS },
  );
}

// ---------------------------------------------------------------------------

export class DeclineRefusedError extends Error {
  constructor(readonly why: Extract<DeclineDecision, { kind: "refuse" }>["why"]) {
    super(`Decline refused: ${why}`);
    this.name = "DeclineRefusedError";
  }
}

/**
 * No. With utilgjengelig_hele_dagen the substitute is also marked unavailable
 * for the rest of the shift's local day, so matching does not ask about
 * anything else that day. No reason is stored (availability has no field
 * for it). Saying no twice is harmless.
 */
export async function declineOffer(
  deps: AnswerDeps,
  caller: SubstituteCaller,
  request: DeclineOfferRequest,
): Promise<void> {
  const { db, clock } = deps;
  await db.runTransaction(
    async (tx) => {
      const now = clock.now().toISOString();
      const found = await readDoc("offer", docRef(db, "offer", request.offerId), tx);
      const decision = decideDecline({ offer: found?.data ?? null, substituteId: caller.substituteId });
      if (decision.kind === "refuse") {
        throw new DeclineRefusedError(decision.why);
      }
      const offer = found!;

      let dayOff: { ref: DocumentReference; data: Availability } | null = null;
      if (request.reason === "utilgjengelig_hele_dagen") {
        const shift = await readDoc("shift", docRef(db, "shift", offer.data.shiftId), tx);
        const school = await readDoc("school", docRef(db, "school", offer.data.schoolId), tx);
        if (shift !== null && school !== null) {
          const ref = docRef(db, "availability", dayOffId(caller.substituteId, shift.data.date));
          const existing = await readDoc("availability", ref, tx);
          const data = dayOffAvailability(caller, shift.data.date, school.data.timeZone, now);
          if (existing === null && data !== null) {
            dayOff = { ref, data };
          }
        }
      }

      // Writes after all reads.
      if (decision.kind === "decline") {
        transitionOffer(tx, db, offer, { to: "declined", set: { respondedAt: now } });
      }
      if (dayOff !== null) {
        createDoc(tx, "availability", dayOff.ref, dayOff.data);
      }
    },
    { maxAttempts: MAX_ATTEMPTS },
  );
}

/** From now (or local midnight, if that is later) to the end of the local date. Null if the day is over. */
export function dayOffAvailability(
  caller: SubstituteCaller,
  date: string,
  timeZone: string,
  now: string,
): Availability | null {
  const day = localDayBounds(date, timeZone);
  if (Date.parse(now) >= Date.parse(day.endsAt)) {
    return null;
  }
  return {
    tenantId: caller.tenantId,
    substituteId: caller.substituteId,
    kind: "unavailable",
    startsAt: Date.parse(now) > Date.parse(day.startsAt) ? now : day.startsAt,
    endsAt: day.endsAt,
    source: "substitute",
    createdAt: now,
  };
}
