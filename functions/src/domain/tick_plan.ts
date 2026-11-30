import type { Instant, SchoolConfig, Shift } from "../generated/types";
import { urgencyOf } from "../matching";
import { firstDispatchAt, maySendAt } from "./quiet_hours";

// The tick (decisions/0012): once a minute, for each school, what should
// happen now? Pure, so every rule about time is tested without Firestore and
// without waiting. services/tick.ts reads the school, asks planTick and does
// what it says.

export interface TickInput {
  now: Instant;
  timeZone: string;
  config: Pick<SchoolConfig, "waves" | "quietHours" | "undoWindowSeconds">;
  /** The school's shifts that are pending, offering or claimed. Others are ignored. */
  shifts: { id: string; data: Shift }[];
  /** When the latest wave for each shift ran (the newest decision's createdAt). Missing: no wave yet. */
  lastWaveAt: Readonly<Record<string, Instant>>;
  /** The accepted offer for each claimed shift, by shift ID. */
  claims: Readonly<Record<string, { offerId: string; respondedAt: Instant }>>;
}

export interface TickPlan {
  /** Pending shifts whose batch window is over: first wave. */
  firstWave: string[];
  /** Offering shifts whose interval has passed, when messages may go out: next wave. */
  nextWave: string[];
  /** Offer IDs of claims whose undo window is over: confirm. */
  confirm: string[];
  /** Offering shifts past their deadline, or already over: escalate. */
  escalate: string[];
}

function addSeconds(instant: Instant, seconds: number): Instant {
  return new Date(Date.parse(instant) + seconds * 1000).toISOString();
}

function atOrAfter(a: Instant, b: Instant): boolean {
  return Date.parse(a) >= Date.parse(b);
}

/**
 * What the tick should do now, for one school.
 *
 * Pending: the first wave runs when the batch window from the shift's
 * createdAt is over, also in quiet hours, so the offers are ready when quiet
 * hours end. The batch window and the other rules come from the wave rule for
 * the shift's urgency right now.
 *
 * Offering, in this order:
 * 1. past the deadline, or already over: escalate
 * 2. no more waves for this urgency (intervalMinutes null): wait
 * 3. messages may not go out now (quiet hours): wait
 * 4. the interval has passed since the last wave was sent: next wave. The
 *    last wave counts as sent at its first dispatch, so a wave run at 21:32
 *    counts from 06:30.
 *
 * Claimed: confirm when the undo window from the yes is over.
 *
 * Each list is sorted, so the result is the same every time.
 */
export function planTick(input: TickInput): TickPlan {
  const {now, timeZone, config } = input;
  const plan: TickPlan = { firstWave: [], nextWave: [], confirm: [], escalate: [] };
  for (const {id, data: shift} of input.shifts) {
    const urgency = urgencyOf(shift.startsAt, now, config.waves);
    const rule = config.waves[urgency];

    if(shift.status === "pending") {
      if(atOrAfter(now, shift.endsAt)) {
        continue;
      }
      if(atOrAfter(now, addSeconds(shift.createdAt, rule.batchWindowSeconds))) {
        plan.firstWave.push(id);
      }
    }else if(shift.status === "offering") {
      const pastDeadline = shift.deadlineAt !== null && atOrAfter(now, shift.deadlineAt);
      if(pastDeadline || atOrAfter(now, shift.endsAt)) {
        plan.escalate.push(id );
        continue;
      }
      const lastWave = input.lastWaveAt[id];
      if(rule.intervalMinutes === null || lastWave === undefined){
        continue;
      }
      if(!maySendAt(now, urgency, config.quietHours, timeZone)){
        continue;
      }
      const sentAt = firstDispatchAt(lastWave, urgency, config.quietHours, timeZone);
      if(atOrAfter(now, addSeconds(sentAt, rule.intervalMinutes * 60))) {
        plan.nextWave.push(id);
      }
    }else if(shift.status === "claimed") {
      const claim = input.claims[id];
      if(claim !== undefined && atOrAfter(now, addSeconds(claim.respondedAt, config.undoWindowSeconds))) {
        plan.confirm.push(claim.offerId);
      }
    }
  }
  plan.firstWave.sort();
  plan.nextWave.sort();
  plan.confirm.sort();
  plan.escalate.sort();
  return plan;

}
