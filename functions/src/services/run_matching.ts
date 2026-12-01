import type { Firestore } from "firebase-admin/firestore";
import { docRef } from "../data/collections";
import { createDoc, readDocs } from "../data/docs";
import type { Clock } from "../domain/clock";
import { sha256 } from "../domain/ids";
import { planMatchingWrites, type RunContext, type ShiftPlan } from "../domain/matching_plan";
import type { RunMatchingNowResponse } from "../generated/types";
import { canonicalInput, match, type MatchingInput } from "../matching";
import { type LoadOptions, loadMatchingInput } from "./load_matching_input";
import { transitionShift } from "./transition";

// One matching run for one school: the next wave for every open shift.
//
//   1. Read the input (load_matching_input.ts), outside a transaction.
//   2. match(), the pure engine, and SHA-256 of canonicalInput() (rule 8).
//   3. Plan the writes (domain/matching_plan.ts).
//   4. Write in one transaction, guarded per shift: the shift must still have
//      the status it had in step 1, and the decision for this wave must not
//      exist yet. A shift that fails the guard is skipped, and the others are
//      written. Skipping is always safe: it only frees candidates.
//
// The decision ID is {shiftId}_{wave}, so two runs that read the same input
// at the same time compete for the same decision document. The transaction
// lets exactly one of them write it.
//
// Started by an admin with runMatchingNow (every open shift), or by the tick
// with actor "system" and the shifts that are due (services/tick.ts).

export interface RunMatchingDeps {
  db: Firestore;
  clock: Clock;
}

/** A new wave from an escalation (step 8B). The tick and runMatchingNow use none. */
export interface RunOptions {
  alreadyAsked?: LoadOptions["alreadyAsked"];
  /**
   * Multiplies every wave size for this run: 2 for the wider wave from an
   * escalation. Part of the input, so it is in the input hash (rule 8).
   */
  waveSizeFactor?: number;
}

export async function runMatching(
  deps: RunMatchingDeps,
  schoolId: string,
  actor: Pick<RunContext, "actor" | "actorId">,
  onlyShiftIds?: readonly string[],
  options: RunOptions = {},
): Promise<RunMatchingNowResponse> {
  const { db } = deps;
  const now = deps.clock.now().toISOString();

  const loaded = await loadMatchingInput(db, schoolId, now, onlyShiftIds, { alreadyAsked: options.alreadyAsked });
  if (loaded === null) {
    return { runId: null, shifts: [] };
  }
  const { quietHours, previouslyOffered } = loaded;
  const input = widen(loaded.input, options.waveSizeFactor ?? 1);
  const result = match(input);
  const inputHash = sha256(canonicalInput(input));
  const plan = planMatchingWrites(input, result, { inputHash, ...actor, quietHours, previouslyOffered });

  const written = await db.runTransaction(async (tx) => {
    // Reads first: the shifts and the decision documents this run wants to create.
    const current = await readDocs(db, "shift", plan.shifts.map((p) => docRef(db, "shift", p.shiftId)), tx);
    const existing = await readDocs(db, "decision", plan.shifts.map((p) => docRef(db, "decision", p.decision.id)), tx);

    const ok = new Set<string>();
    for (const shiftPlan of plan.shifts) {
      const shift = current.find((s) => s.id === shiftPlan.shiftId);
      if (shift === undefined || !stillValid(shiftPlan, shift.data.status, existing.map((d) => d.id))) {
        continue;
      }
      ok.add(shiftPlan.shiftId);
      createDoc(tx, "decision", docRef(db, "decision", shiftPlan.decision.id), shiftPlan.decision.data);
      for (const offer of shiftPlan.offers) {
        createDoc(tx, "offer", docRef(db, "offer", offer.id), offer.data);
      }
      if (shiftPlan.transition !== null) {
        transitionShift(tx, db, shift, shiftPlan.transition, now);
      }
    }
    return ok;
  });

  return {
    runId: plan.runId,
    shifts: plan.shifts.map((p) => ({
      shiftId: p.shiftId,
      wave: p.wave,
      offers: written.has(p.shiftId) ? p.offers.length : 0,
      written: written.has(p.shiftId),
    })),
  };
}

function widen(input: MatchingInput, factor: number): MatchingInput {
  if (factor === 1) {
    return input;
  }
  type Waves = MatchingInput["config"]["waves"];
  const wider = (rule: Waves[keyof Waves]) => ({
    ...rule,
    waveSize: rule.waveSize === null ? null : rule.waveSize * factor,
  });
  const { calm, normal, urgent, critical } = input.config.waves;
  const waves: Waves = { calm: wider(calm), normal: wider(normal), urgent: wider(urgent), critical: wider(critical) };
  return { ...input, config: { ...input.config, waves } };
}

function stillValid(plan: ShiftPlan, status: string, existingDecisionIds: string[]): boolean {
  return status === plan.expectedStatus && !existingDecisionIds.includes(plan.decision.id);
}
