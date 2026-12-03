import type { ShiftStatus } from "../generated/types";

// When does the person who is away hear that every lesson has a substitute
// (step 10A, decisions/0018)? Once, the moment the last shift of the absence
// is covered. Pure: onShiftWritten in index.ts reads the shifts of the
// absence before and after the change, and sends the push when this says so.
//
// Covered:     confirmed, completed, manually_assigned. Not claimed: a yes
//              can be undone for two minutes, so it is not covered yet.
// Not needed:  withdrawn and cancelled. They are left out of the count.
// Waiting:     everything else (pending, offering, claimed, escalated,
//              unfilled).
//
// All covered means: at least one shift that is needed, and every needed
// shift covered. Newly covered means: all covered after, and not before. So
// the push comes once, not again when something changes later, and never
// for an absence where every shift was withdrawn.

/** Written by Eirik in step 10A. The tests in covered.test.ts say what it must do. */
export function isNewlyCovered(before: readonly ShiftStatus[], after: readonly ShiftStatus[]): boolean {
  return allCovered(after) && !allCovered(before);
}

function allCovered(statuses: readonly ShiftStatus[]): boolean {
  const needed = statuses.filter((s) => !NOT_NEEDED.has(s));
  return needed.length > 0 && needed.every((s) => COVERED.has(s));
}

export const COVERED: ReadonlySet<ShiftStatus> = new Set(["confirmed", "completed", "manually_assigned"]);

export const NOT_NEEDED: ReadonlySet<ShiftStatus> = new Set(["withdrawn", "cancelled"]);
