import type { Firestore } from "firebase-admin/firestore";
import { collection, docRef } from "../data/collections";
import { createDoc, type Doc, readDoc, readDocs, readQuery, writeDoc } from "../data/docs";
import type { Clock } from "../domain/clock";
import { adminTaskId } from "../domain/ids";
import { decideWithdraw, type WithdrawCaller, type WithdrawDecision } from "../domain/withdraw_rules";
import type { Offer } from "../generated/types";
import { prepareWithdrawEscalations } from "./escalation";
import { transitionOffer, transitionShift } from "./transition";

// The person is back: withdraw the absence (plan 6.3, "withdrawn: læreren
// melder seg frisk igjen"). One transaction, the same pattern as the answers:
//   1. read the absence and its shifts
//   2. ask the pure rules (domain/withdraw_rules.ts)
//   3. read what the decision needs: open offers, existing tasks
//   4. write: absence withdrawn, open shifts and their offers withdrawn, a
//      task for every shift a substitute already has
// Notifying the substitutes who had an offer comes with dispatch in step 8.

export interface WithdrawAbsenceDeps {
  db: Firestore;
  clock: Clock;
}

/** Firestore allows at most 30 values in an "in" filter. */
const IN_LIMIT = 30;

export async function withdrawAbsence(
  deps: WithdrawAbsenceDeps,
  caller: WithdrawCaller,
  absenceId: string,
): Promise<WithdrawDecision> {
  const { db, clock } = deps;

  return db.runTransaction(async (tx) => {
    const now = clock.now().toISOString();

    const absence = await readDoc("absence", docRef(db, "absence", absenceId), tx);
    const shifts = absence
      ? await readQuery("shift", collection(db, "shift").where("absenceId", "==", absenceId), tx)
      : [];

    const decision = decideWithdraw({ absenceId, absence: absence?.data ?? null, shifts, caller, now });
    if (decision.kind !== "withdraw") {
      return decision;
    }

    // More reads, now that we know which shifts are affected.
    const openOffers: Doc<Offer>[] = [];
    for (let i = 0; i < decision.withdrawShiftIds.length; i += IN_LIMIT) {
      const chunk = decision.withdrawShiftIds.slice(i, i + IN_LIMIT);
      openOffers.push(
        ...(await readQuery(
          "offer",
          collection(db, "offer").where("shiftId", "in", chunk).where("status", "in", ["queued", "sent"]),
          tx,
        )),
      );
    }
    const taskRefs = decision.needAdminShiftIds.map((id) =>
      docRef(db, "adminTask", adminTaskId(id, "withdrawn_with_assignment")),
    );
    const existingTasks = await readDocs(db, "adminTask", taskRefs, tx);
    // Escalated shifts being withdrawn: their escalations close as withdrawn (step 8B).
    const closeEscalations = await prepareWithdrawEscalations(
      db,
      tx,
      shifts.filter((s) => decision.withdrawShiftIds.includes(s.id) && s.data.status === "escalated").map((s) => s.id),
    );

    // Writes.
    writeDoc(tx, "absence", docRef(db, "absence", absenceId), { ...absence!.data, status: "withdrawn" });

    const actor = absence!.data.staffId === caller.staffId ? "staff" : "admin";
    for (const shift of shifts.filter((s) => decision.withdrawShiftIds.includes(s.id))) {
      transitionShift(
        tx,
        db,
        shift,
        { to: "withdrawn", actor, actorId: caller.staffId, offerId: null, cause: "absence_withdrawn" },
        now,
      );
    }
    for (const offer of openOffers) {
      transitionOffer(tx, db, offer, { to: "withdrawn" });
    }
    closeEscalations(caller.staffId, now);
    for (const shiftId of decision.needAdminShiftIds) {
      const ref = docRef(db, "adminTask", adminTaskId(shiftId, "withdrawn_with_assignment"));
      if (!existingTasks.some((t) => t.id === ref.id)) {
        createDoc(tx, "adminTask", ref, {
          tenantId: absence!.data.tenantId,
          schoolId: absence!.data.schoolId,
          kind: "withdrawn_with_assignment",
          status: "open",
          absenceId,
          shiftId,
          staffId: null,
          substituteId: null,
          escalationId: null,
          createdAt: now,
          resolvedAt: null,
          resolvedBy: null,
        });
      }
    }
    return decision;
  });
}
