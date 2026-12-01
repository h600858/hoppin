import type { Instant, UnavailableRefusal } from "../generated/types";

// What "Sett meg utilgjengelig" does (step 9, setUnavailable). Pure.
//
// The period is checked, and then:
//   - sent offers in the period are declined, so the next wave can go on
//   - queued offers in the period are withdrawn: she was never asked
//   - shifts she already has in the period are left as they are. The status
//     machine has no way back from a confirmed shift, and the school must
//     know. The app tells her to call the school.

/** About three months. A longer absence is something to tell the school. */
export const MAX_UNAVAILABLE_DAYS = 92;

export function checkPeriod(startsAt: Instant, endsAt: Instant, now: Instant): UnavailableRefusal | null {
  const start = Date.parse(startsAt);
  const end = Date.parse(endsAt);
  if (end <= start) return "ends_before_start";
  if (end <= Date.parse(now)) return "in_the_past";
  if (end - start > MAX_UNAVAILABLE_DAYS * 24 * 3600_000) return "too_long";
  return null;
}

export interface PeriodFacts {
  startsAt: Instant;
  endsAt: Instant;
  /** Her open offers, with the time of their shift. */
  openOffers: readonly { offerId: string; status: "queued" | "sent"; startsAt: Instant; endsAt: Instant }[];
  /** Shifts she has: claimed, confirmed or assigned by hand, not cancelled. */
  heldShifts: readonly { shiftId: string; startsAt: Instant; endsAt: Instant }[];
}

export interface PeriodPlan {
  decline: string[];
  withdraw: string[];
  conflicts: string[];
}

function overlaps(aStart: Instant, aEnd: Instant, bStart: Instant, bEnd: Instant): boolean {
  return Date.parse(aStart) < Date.parse(bEnd) && Date.parse(bStart) < Date.parse(aEnd);
}

export function planUnavailable(facts: PeriodFacts): PeriodPlan {
  const inPeriod = (s: { startsAt: Instant; endsAt: Instant }) => overlaps(s.startsAt, s.endsAt, facts.startsAt, facts.endsAt);
  const open = facts.openOffers.filter(inPeriod);
  return {
    decline: open.filter((o) => o.status === "sent").map((o) => o.offerId).sort(),
    withdraw: open.filter((o) => o.status === "queued").map((o) => o.offerId).sort(),
    conflicts: [...new Set(facts.heldShifts.filter(inPeriod).map((s) => s.shiftId))].sort(),
  };
}
