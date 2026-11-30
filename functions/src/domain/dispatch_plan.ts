import type { Channel, Instant, SchoolConfig, Substitute } from "../generated/types";
import type { Urgency } from "../matching";
import { maySendAt } from "./quiet_hours";

// What goes out now (plan 8.1, the ladder). Pure, like planTick: the tick
// reads the open offers and asks planDispatch, and services/dispatch.ts does
// what it says. Every rule about channels and time is tested here.
//
// The ladder:
//   1. push first
//   2. SMS when the push has not been opened after smsFallbackDelaySeconds,
//      or at once when the push failed
//   3. push and SMS at once when the shift is urgent or critical
//   4. only SMS for a substitute without the app, or who asked for SMS
//   5. when the shift is taken: push only, never SMS (onOfferWritten, not here)
// Around it:
//   - dispatchEnabled false (the kill switch): nothing goes out
//   - quiet hours: nothing goes out, unless maySendAt allows it
//   - maxSmsPerDay: no more SMS today. A push still goes. An offer that
//     can only go by SMS waits, and the school gets a task.

export interface DispatchOffer {
  id: string;
  status: "queued" | "sent";
  /** When the offer went out. Null while queued. */
  sentAt: Instant | null;
  /** The urgency of its shift right now. */
  urgency: Urgency;
  /** The substitute has at least one device registered for push. */
  hasApp: boolean;
  preference: Substitute["preferences"]["notificationChannel"];
  /** A push message exists for this offer. */
  pushSent: boolean;
  /** The push failed: no device took it. Then the SMS need not wait. */
  pushFailed: boolean;
  /** An SMS message exists for this offer. */
  smsSent: boolean;
  /** The substitute has opened the push or the offer in the app. */
  pushOpened: boolean;
}

export interface DispatchInput {
  now: Instant;
  timeZone: string;
  config: Pick<SchoolConfig, "dispatchEnabled" | "quietHours" | "smsFallbackDelaySeconds" | "maxSmsPerDay">;
  /** Open offers on offering shifts, most important first. SMS is given out in this order. */
  offers: readonly DispatchOffer[];
  /** SMS the school has sent today, local date. */
  smsSentToday: number;
}

export interface DispatchPlan {
  /** Queued offers to send now, with the channels to use. */
  send: { offerId: string; channels: Channel[] }[];
  /** Sent offers that get the SMS fallback now. */
  fallback: string[];
  /** An SMS was held back by maxSmsPerDay. */
  smsCapReached: boolean;
}

function addSeconds(instant: Instant, seconds: number): Instant {
  return new Date(Date.parse(instant) + seconds * 1000).toISOString();
}

export function planDispatch(input: DispatchInput): DispatchPlan {
  const { now, timeZone, config } = input;
  const plan: DispatchPlan = { send: [], fallback: [], smsCapReached: false };
  if (!config.dispatchEnabled) {
    return plan;
  }
  let smsLeft = config.maxSmsPerDay - input.smsSentToday;
  const takeSms = (): boolean => {
    if (smsLeft > 0) {
      smsLeft--;
      return true;
    }
    plan.smsCapReached = true;
    return false;
  };
  for (const offer of input.offers) {
    if (!maySendAt(now, offer.urgency, config.quietHours, timeZone)) {
      continue;
    }
    if(offer.status === "queued"){
      let channels: Channel[];
      if (!offer.hasApp || offer.preference === "sms") {
        channels = ["sms"];
      } else if (offer.urgency === "urgent" || offer.urgency === "critical") {
        channels = ["push", "sms"];
      } else {
        channels = ["push"];
      }
      if (channels.includes("sms") && !takeSms()) {
        channels = channels.filter((c) => c !== "sms");

      }
      if (channels.length > 0) {
        plan.send.push({ offerId: offer.id, channels });
      }
    }else {
      const due = offer.pushFailed || (offer.sentAt != null && Date.parse(now) >= Date.parse(addSeconds(offer.sentAt, config.smsFallbackDelaySeconds)));
      if ( offer.pushSent && !offer.smsSent && !offer.pushOpened && due && takeSms()) {
        plan.fallback.push(offer.id);
      }
    }
    }
    return plan;
}
