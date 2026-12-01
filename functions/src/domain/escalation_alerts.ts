import type { Instant, SchoolConfig } from "../generated/types";
import type { Urgency } from "../matching";
import { maySendAt } from "./quiet_hours";

// Who among the admins gets an alert about an open escalation now (plan 7.7):
// push to everyone in escalationStaffIds at once, and SMS when the push has
// not been opened after smsFallbackDelaySeconds, or at once for someone
// without the app. Pure, like planDispatch. The tick asks it every minute
// for each open escalation.
//
// The kill switch and the quiet hours hold as for offers. The SMS cap does
// not: it guards against loops in the offers, and an escalation is the one
// message the school must not miss.

export interface AlertRecipient {
  staffId: string;
  hasApp: boolean;
  /** When the push went out. Null before. */
  pushSentAt: Instant | null;
  pushFailed: boolean;
  pushOpened: boolean;
  smsSent: boolean;
}

export interface AlertInput {
  now: Instant;
  timeZone: string;
  config: Pick<SchoolConfig, "dispatchEnabled" | "quietHours" | "smsFallbackDelaySeconds">;
  /** The urgency of the shift now, for the quiet hours. */
  urgency: Urgency;
  /** No alert about a shift that is over. */
  shiftEndsAt: Instant;
  recipients: readonly AlertRecipient[];
}

export interface AlertPlan {
  push: string[];
  sms: string[];
}

export function planEscalationAlerts(input: AlertInput): AlertPlan {
  const { now, config } = input;
  const plan: AlertPlan = { push: [], sms: [] };
  if (
    !config.dispatchEnabled ||
    Date.parse(now) >= Date.parse(input.shiftEndsAt) ||
    !maySendAt(now, input.urgency, config.quietHours, input.timeZone)
  ) {
    return plan;
  }
  for (const r of input.recipients) {
    if (r.smsSent) {
      continue;
    }
    if (!r.hasApp && r.pushSentAt === null) {
      plan.sms.push(r.staffId);
    } else if (r.pushSentAt === null) {
      plan.push.push(r.staffId);
    } else if (
      !r.pushOpened &&
      (r.pushFailed || Date.parse(now) >= Date.parse(r.pushSentAt) + config.smsFallbackDelaySeconds * 1000)
    ) {
      plan.sms.push(r.staffId);
    }
  }
  return plan;
}
