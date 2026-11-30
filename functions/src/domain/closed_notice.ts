import type { OfferStatus } from "../generated/types";
import type { ClosedReason } from "../dispatch/texts";

// When does a substitute hear that an offer closed? Plan 8.1 step 5: when the
// shift is taken by someone else, by push and never by SMS. Also when the
// absence is withdrawn, so nobody keeps the morning free for nothing.
//
// Only for offers that went out (sent). A queued offer never reached anyone.
// An offer that expired at the deadline gets no message: the answer page and
// the app say so if she looks.

export function closedReason(before: OfferStatus | null, after: OfferStatus | null): ClosedReason | null {
  if (before !== "sent") {
    return null;
  }
  if (after === "superseded") {
    return "taken";
  }
  if (after === "withdrawn") {
    return "cancelled";
  }
  return null;
}
