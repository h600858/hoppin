import type { Absence, Instant, Shift } from "../generated/types";

// What happens when an absence is withdrawn (the person is back). Pure, like
// answer_rules.ts: services/withdraw_absence.ts reads the documents in a
// transaction, asks decideWithdraw and writes what it decided.

/** The staff member calling, from the auth claims (decisions/0009). */
export interface WithdrawCaller {
  tenantId: string;
  schoolIds: string[];
  staffId: string;
  admin: boolean;
}

export interface WithdrawFacts {
  absenceId: string;
  /** Null when it does not exist. */
  absence: Absence | null;
  /** Every shift built from the absence. */
  shifts: { id: string; data: Shift }[];
  caller: WithdrawCaller;
  now: Instant;
}

export type WithdrawDecision =
  /** Missing, or not the caller's to withdraw. The two look the same. */
  | { kind: "refuse" }
  /** Withdrawn before. Answer ok and change nothing. */
  | { kind: "already_withdrawn" }
  | {
      kind: "withdraw";
      /** Shifts still looking for a substitute: they become withdrawn, with their open offers. */
      withdrawShiftIds: string[];
      /**
       * Shifts a substitute already has, that have not ended. The status
       * machine has no way back from these (open-questions 10), so they are
       * left as they are and get a withdrawn_with_assignment task.
       */
      needAdminShiftIds: string[];
    };

/** Statuses that are still looking for a substitute. */
const STILL_OPEN: readonly Shift["status"][] = ["pending", "offering"];

/** Statuses where a substitute has the shift. */
const HAS_SUBSTITUTE: readonly Shift["status"][] = ["claimed", "confirmed", "manually_assigned"];

/**
 * Decides what withdrawing an absence does.
 *
 * - The person who is away may withdraw it, and so may an admin at the school.
 * - Pending and offering shifts are withdrawn.
 * - Shifts a substitute has, that have not ended, need an admin.
 * - Everything else (escalated, ended, already closed) is left alone. An
 *   escalated shift is already with the admin, who sees that the absence is
 *   withdrawn.
 */
export function decideWithdraw(facts: WithdrawFacts): WithdrawDecision {
  const {absence, caller} = facts;
  if(absence === null || absence.tenantId !== caller.tenantId ){
    return { kind: "refuse" };
  }

  // Only the person who is away, or an admin at the school, may withdraw.
  const isOwner = absence.staffId !== null && absence.staffId === caller.staffId;
  const isAdmin = caller.admin && caller.schoolIds.includes(absence.schoolId);
  if (!isOwner && !isAdmin) {
    return { kind: "refuse" };
  }

  if(absence.status === "withdrawn"){
    return { kind: "already_withdrawn" };
  }

  const withdrawShiftsIds: string[] = [];
  const needAdminShiftIds: string[] = [];

  for (const { id, data } of facts.shifts) {
    if (STILL_OPEN.includes(data.status)) {
      withdrawShiftsIds.push(id);
    } else if (HAS_SUBSTITUTE.includes(data.status) && Date.parse(data.endsAt) > Date.parse(facts.now)) {
      needAdminShiftIds.push(id);
    }
  }
  
  return { kind: "withdraw", withdrawShiftIds: withdrawShiftsIds.sort(), needAdminShiftIds: needAdminShiftIds.sort() };
}
