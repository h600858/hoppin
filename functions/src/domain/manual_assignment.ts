import type { HardFilterName, Instant, LocalDate, ManualAssignmentRefusal, ShiftStatus } from "../generated/types";

// May an admin give a shift to this substitute? (step 8B, assignManually).
// Since step 11B also before escalation: an admin can override at any time
// (plan 4.1, decisions/0021). Pure. services/escalation.ts reads the facts and asks the
// matching engine which hard filter, if any, would exclude her.
//
// An admin who has talked to a substitute on the phone may skip two filters:
// "already asked" (she said no in the app, then yes on the phone) and "open
// offer" (she has an unanswered offer for another shift). Every other hard
// filter still holds. The police certificate is checked here as well as in
// the engine, so this rule never depends on a configuration (rule 10).

export interface ManualAssignmentFacts {
  shiftStatus: ShiftStatus;
  shiftDate: LocalDate;
  shiftEndsAt: Instant;
  now: Instant;
  /** She is in the school's pool: her schoolIds, or the tenant when the school shares its pool. */
  inPool: boolean;
  /** When her police certificate runs out. Null when none is registered. */
  policeCertificateExpiresOn: LocalDate | null;
  /** The first hard filter the engine says excludes her, or null. */
  excludedBy: HardFilterName | null;
}

export type ManualAssignmentDecision = { ok: true } | { ok: false; refusal: ManualAssignmentRefusal };

/** The statuses an admin may assign from. Not claimed: a substitute is taking it right now. */
export const ASSIGNABLE: readonly ShiftStatus[] = ["pending", "offering", "escalated", "unfilled"];

/** The filters a phone call may overrule. */
export const SKIPPED_FOR_MANUAL: readonly HardFilterName[] = ["already_asked", "open_offer"];

export function decideManualAssignment(facts: ManualAssignmentFacts): ManualAssignmentDecision {
  if (facts.shiftStatus === "claimed") {
    return { ok: false, refusal: "claimed" };
  }
  if (!ASSIGNABLE.includes(facts.shiftStatus)) {
    return { ok: false, refusal: "not_open" };
  }
  if (Date.parse(facts.now) >= Date.parse(facts.shiftEndsAt)){
    return {ok:false, refusal: "ended"};
  }
  if(!facts.inPool){
    return {ok:false, refusal: "not_in_pool"};
  }

  //rule 10: valid on the day of the shift, never skipped

  const certificate = facts.policeCertificateExpiresOn;
  if(certificate === null || certificate <= facts.shiftDate){
    return {ok : false, refusal: "police_certificate"};
  }
  if (facts.excludedBy !== null && !SKIPPED_FOR_MANUAL.includes(facts.excludedBy)){
    return {ok:false, refusal: facts.excludedBy as ManualAssignmentRefusal};
  }
  return {ok:true};
}
