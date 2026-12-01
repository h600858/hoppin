import type {
  Channel,
  Decision,
  Instant,
  Offer,
  ShiftStatus,
  Substitute,
} from "../generated/types";
import { type MatchingInput, type MatchingResult, offerReasons } from "../matching";
import { decisionId, offerId, reofferId, runId } from "./ids";
import { firstDispatchAt, type QuietHours } from "./quiet_hours";
import type { ShiftChange } from "./transitions";

// Turns the result of match() into the documents runMatching writes. Pure, so
// what a run writes is unit tested without Firestore. services/run_matching.ts
// reads the input, calls match(), calls this, and writes the plan in one
// transaction.
//
// Per shift in the run:
//   - one decision (rule 8), also when nobody was selected
//   - one queued offer per selected substitute
//   - pending -> offering, with the deadline, on the first wave

export interface RunContext {
  /** SHA-256 of canonicalInput(input), hex. */
  inputHash: string;
  /** Who started the run, for the shift event. */
  actor: "system" | "admin";
  actorId: string | null;
  /** The school's quiet hours. The deadline counts from the first moment messages may go out. */
  quietHours: QuietHours;
  /**
   * Everyone who has had an offer on each shift before. Someone asked again
   * (a new wave from an escalation, step 8B) gets an offer with its own ID,
   * so the first offer stays as it was.
   */
  previouslyOffered?: Readonly<Record<string, readonly string[]>>;
}

export interface ShiftPlan {
  shiftId: string;
  wave: number;
  /** The status the shift had when the input was read. The write is skipped if it has changed. */
  expectedStatus: ShiftStatus;
  decision: { id: string; data: Decision };
  offers: { id: string; data: Offer }[];
  /** Null when the shift keeps its status. */
  transition: ShiftChange | null;
}

export interface MatchingPlan {
  runId: string;
  shifts: ShiftPlan[];
}

export function planMatchingWrites(
  input: MatchingInput,
  result: MatchingResult,
  context: RunContext,
): MatchingPlan {
  const id = runId(context.inputHash);
  const now = input.now;
  const shifts = result.shifts.map((shiftResult): ShiftPlan => {
    const toFill = input.shifts.find((s) => s.id === shiftResult.shiftId);
    if (toFill === undefined) {
      throw new Error(`match() returned unknown shift ${shiftResult.shiftId}`);
    }
    const shift = toFill.shift;

    // The deadline is set by the first wave and kept by later ones. Every
    // offer on the shift expires with it. It counts from the first moment a
    // message may go out: a run at 21:32 gets its deadline from 06:30
    // (decisions/0012).
    const firstDispatch = firstDispatchAt(now, shiftResult.urgency, context.quietHours, input.timeZone);
    const deadlineAt =
      shift.deadlineAt ?? addMinutes(firstDispatch, input.config.waves[shiftResult.urgency].deadlineMinutes);

    const decision: Decision = {
      tenantId: shift.tenantId,
      schoolId: shift.schoolId,
      shiftId: shiftResult.shiftId,
      runId: id,
      wave: shiftResult.wave,
      inputHash: context.inputHash,
      algorithmVersion: result.algorithmVersion,
      configVersion: result.configVersion,
      createdAt: now,
      candidates: shiftResult.candidates,
    };
    const decisionDocId = decisionId(shiftResult.shiftId, shiftResult.wave);

    const offers = shiftResult.candidates
      .filter((c) => c.selected)
      .map((c) => {
        const candidate = input.candidates.find((x) => x.id === c.substituteId);
        if (candidate === undefined || c.score === null || c.components === null) {
          throw new Error(`Selected candidate ${c.substituteId} has no score`);
        }
        const offer: Offer = {
          tenantId: shift.tenantId,
          schoolId: shift.schoolId,
          shiftId: shiftResult.shiftId,
          substituteId: c.substituteId,
          decisionId: decisionDocId,
          wave: shiftResult.wave,
          score: c.score,
          reasons: offerReasons(candidate, shift, c.components, input.timeZone),
          channel: initialChannel(candidate.substitute),
          status: "queued",
          createdAt: now,
          sentAt: null,
          expiresAt: deadlineAt,
          respondedAt: null,
        };
        const askedBefore = context.previouslyOffered?.[shiftResult.shiftId]?.includes(c.substituteId) ?? false;
        const id = askedBefore
          ? reofferId(shiftResult.shiftId, c.substituteId, shiftResult.wave)
          : offerId(shiftResult.shiftId, c.substituteId);
        return { id, data: offer };
      });

    // Also with no offers: the shift then waits for the next wave, or
    // escalates at the deadline, instead of staying pending (decisions/0012).
    const transition: ShiftChange | null =
      shift.status === "pending"
        ? {
            to: "offering",
            actor: context.actor,
            actorId: context.actorId,
            offerId: null,
            cause: "matching",
            set: { deadlineAt },
          }
        : null;

    return {
      shiftId: shiftResult.shiftId,
      wave: shiftResult.wave,
      expectedStatus: shift.status,
      decision: { id: decisionDocId, data: decision },
      offers,
      transition,
    };
  });
  return { runId: id, shifts };
}

/**
 * The first channel an offer goes out on. Without the app (no authUid) only
 * SMS works. "both" starts with push, and dispatch falls back to SMS (step 8).
 */
export function initialChannel(substitute: Substitute): Channel {
  if (substitute.authUid === null) return "sms";
  return substitute.preferences.notificationChannel === "sms" ? "sms" : "push";
}

function addMinutes(instant: Instant, minutes: number): Instant {
  return new Date(Date.parse(instant) + minutes * 60_000).toISOString();
}
