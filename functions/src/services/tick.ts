import { Timestamp } from "firebase-admin/firestore";
import { logger } from "firebase-functions/logger";
import { collection, docRef } from "../data/collections";
import { type Doc, readDoc, readQuery } from "../data/docs";
import { planTick, type TickPlan } from "../domain/tick_plan";
import type { Decision } from "../generated/types";
import { confirmClaim } from "./answers";
import { type DispatchDeps, type DispatchSummary, dispatchSchool } from "./dispatch";
import { runMatching } from "./run_matching";
import { transitionOffer, transitionShift } from "./transition";

// The tick (decisions/0012). Cloud Scheduler runs it every minute; in the
// emulator, `npm run tick` runs one. For each school:
//   1. read the open shifts, their latest waves and their claims
//   2. ask planTick (domain/tick_plan.ts) what should happen now
//   3. escalate, confirm, and run the waves that are due, in that order, so
//      an escalated shift never gets one more wave
//   4. send what is due (step 8): new offers, and SMS after unopened push
// One school failing is logged and does not stop the others.

/** The tick also sends, so it needs the gateways (services/dispatch.ts). */
export type TickDeps = DispatchDeps;

export interface TickSummary extends TickPlan {
  schoolId: string;
  dispatched: DispatchSummary;
}

/** Firestore allows at most 30 values in an "in" filter. */
const IN_LIMIT = 30;

export async function tickAll(deps: TickDeps): Promise<TickSummary[]> {
  const schools = await readQuery("school", collection(deps.db, "school"));
  const summaries: TickSummary[] = [];
  for (const school of schools) {
    try {
      summaries.push(await tickSchool(deps, school.id));
    } catch (error) {
      logger.error("Tick failed for school", { schoolId: school.id, error: String(error) });
    }
  }
  return summaries;
}

export async function tickSchool(deps: TickDeps, schoolId: string): Promise<TickSummary> {
  const { db, clock } = deps;
  const now = clock.now().toISOString();

  const school = await readDoc("school", docRef(db, "school", schoolId));
  const config = await readDoc("schoolConfig", docRef(db, "schoolConfig", schoolId));
  if (school === null || config === null) {
    throw new Error(`School ${schoolId} or its configuration is missing`);
  }

  const shifts = await readQuery(
    "shift",
    collection(db, "shift").where("schoolId", "==", schoolId).where("status", "in", ["pending", "offering", "claimed"]),
  );
  const ids = shifts.map((s) => s.id);
  const decisions = await inChunks(ids, (chunk) =>
    readQuery("decision", collection(db, "decision").where("shiftId", "in", chunk)),
  );
  const claimedIds = shifts.filter((s) => s.data.status === "claimed").map((s) => s.id);
  const accepted = await inChunks(claimedIds, (chunk) =>
    readQuery("offer", collection(db, "offer").where("shiftId", "in", chunk).where("status", "==", "accepted")),
  );

  const plan = planTick({
    now,
    timeZone: school.data.timeZone,
    config: config.data,
    shifts,
    lastWaveAt: latestWaves(decisions),
    claims: Object.fromEntries(
      accepted
        .filter((o) => o.data.respondedAt !== null)
        .map((o) => [o.data.shiftId, { offerId: o.id, respondedAt: o.data.respondedAt! }]),
    ),
  });

  for (const shiftId of plan.escalate) {
    await escalateShift(deps, shiftId);
  }
  for (const offerId of plan.confirm) {
    await confirmClaim(deps, offerId);
  }
  const due = [...plan.firstWave, ...plan.nextWave];
  if (due.length > 0) {
    await runMatching(deps, schoolId, { actor: "system", actorId: null }, due);
  }
  const dispatched = await dispatchSchool(deps, school, config);
  return { schoolId, ...plan, dispatched };
}

/**
 * The deadline has passed: offering -> escalated, and the open offers close
 * (sent ones expire, queued ones are withdrawn). The escalation itself, a
 * message to the school with a ranked list, comes in step 8B.
 */
export async function escalateShift(deps: Pick<TickDeps, "db" | "clock">, shiftId: string): Promise<boolean> {
  const { db, clock } = deps;
  return db.runTransaction(async (tx) => {
    const now = clock.now().toISOString();
    const shift = await readDoc("shift", docRef(db, "shift", shiftId), tx);
    if (shift === null || shift.data.status !== "offering") {
      return false;
    }
    const open = await readQuery(
      "offer",
      collection(db, "offer").where("shiftId", "==", shiftId).where("status", "in", ["queued", "sent"]),
      tx,
    );
    transitionShift(tx, db, shift, { to: "escalated", actor: "system", actorId: null, offerId: null, cause: "deadline" }, now);
    for (const offer of open) {
      transitionOffer(tx, db, offer, { to: offer.data.status === "sent" ? "expired" : "withdrawn" });
    }
    return true;
  });
}

/** callResults older than a day are only needed for retries, which never come that late (decisions/0009). */
export async function cleanupCallResults(deps: Pick<TickDeps, "db" | "clock">): Promise<number> {
  const { db, clock } = deps;
  const dayAgo = Timestamp.fromMillis(clock.now().getTime() - 24 * 3600_000);
  const old = await collection(db, "callResult").where("createdAt", "<", dayAgo).get();
  const writer = db.bulkWriter();
  for (const doc of old.docs) {
    void writer.delete(doc.ref);
  }
  await writer.close();
  return old.size;
}

function latestWaves(decisions: Doc<Decision>[]): Record<string, string> {
  const latest: Record<string, { wave: number; at: string }> = {};
  for (const { data } of decisions) {
    const current = latest[data.shiftId];
    if (current === undefined || data.wave > current.wave) {
      latest[data.shiftId] = { wave: data.wave, at: data.createdAt };
    }
  }
  return Object.fromEntries(Object.entries(latest).map(([id, { at }]) => [id, at]));
}

async function inChunks<T>(values: string[], read: (chunk: string[]) => Promise<T[]>): Promise<T[]> {
  const result: T[] = [];
  for (let i = 0; i < values.length; i += IN_LIMIT) {
    result.push(...(await read(values.slice(i, i + IN_LIMIT))));
  }
  return result;
}
