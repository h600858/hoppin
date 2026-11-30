import { describe, expect, it } from "vitest";
import { type DispatchInput, type DispatchOffer, planDispatch } from "./dispatch_plan";

// The fasit for planDispatch (plan 8.1). Thursday 19 November 2026 in Oslo.
// 06:00 UTC is 07:00 local, outside the quiet hours 21:00 to 06:30.

const MORNING = "2026-11-19T06:00:00.000Z";
/** 22:00 local, inside quiet hours. */
const EVENING = "2026-11-18T21:00:00.000Z";

function offer(overrides: Partial<DispatchOffer> = {}): DispatchOffer {
  return {
    id: "o1",
    status: "queued",
    sentAt: null,
    urgency: "normal",
    hasApp: true,
    preference: "push",
    pushSent: false,
    pushFailed: false,
    smsSent: false,
    pushOpened: false,
    ...overrides,
  };
}

/** A push sent `secondsAgo` before MORNING that nobody has opened. */
function sentPush(secondsAgo: number, overrides: Partial<DispatchOffer> = {}): DispatchOffer {
  return offer({
    status: "sent",
    sentAt: new Date(Date.parse(MORNING) - secondsAgo * 1000).toISOString(),
    pushSent: true,
    ...overrides,
  });
}

function input(offers: DispatchOffer[], overrides: Partial<DispatchInput> = {}): DispatchInput {
  return {
    now: MORNING,
    timeZone: "Europe/Oslo",
    config: {
      dispatchEnabled: true,
      quietHours: { start: "21:00", end: "06:30", allowCritical: false },
      smsFallbackDelaySeconds: 120,
      maxSmsPerDay: 200,
    },
    offers,
    smsSentToday: 0,
    ...overrides,
  };
}

const nothing = { send: [], fallback: [], smsCapReached: false };

describe("planDispatch: the first message", () => {
  it("sends push first (step 1)", () => {
    expect(planDispatch(input([offer()]))).toEqual({ ...nothing, send: [{ offerId: "o1", channels: ["push"] }] });
  });

  it("treats both as push first, with SMS as the fallback", () => {
    expect(planDispatch(input([offer({ preference: "both" })])).send).toEqual([{ offerId: "o1", channels: ["push"] }]);
  });

  it("sends calm shifts by push too", () => {
    expect(planDispatch(input([offer({ urgency: "calm" })])).send).toEqual([{ offerId: "o1", channels: ["push"] }]);
  });

  it.each(["urgent", "critical"] as const)("sends push and SMS at once when %s (step 3)", (urgency) => {
    expect(planDispatch(input([offer({ urgency })])).send).toEqual([{ offerId: "o1", channels: ["push", "sms"] }]);
  });

  it("sends only SMS to a substitute without the app (step 4)", () => {
    expect(planDispatch(input([offer({ hasApp: false })])).send).toEqual([{ offerId: "o1", channels: ["sms"] }]);
  });

  it("sends only SMS to a substitute without the app, also when urgent", () => {
    expect(planDispatch(input([offer({ hasApp: false, urgency: "urgent" })])).send).toEqual([
      { offerId: "o1", channels: ["sms"] },
    ]);
  });

  it("sends only SMS to a substitute who asked for SMS", () => {
    expect(planDispatch(input([offer({ preference: "sms" })])).send).toEqual([{ offerId: "o1", channels: ["sms"] }]);
  });

  it("keeps the order it was given", () => {
    const plan = planDispatch(input([offer({ id: "b" }), offer({ id: "a", hasApp: false })]));
    expect(plan.send.map((s) => s.offerId)).toEqual(["b", "a"]);
  });
});

describe("planDispatch: the SMS fallback (step 2)", () => {
  it("waits while the delay runs", () => {
    expect(planDispatch(input([sentPush(119)]))).toEqual(nothing);
  });

  it("sends SMS when the delay is over and the push is not opened", () => {
    expect(planDispatch(input([sentPush(120)]))).toEqual({ ...nothing, fallback: ["o1"] });
  });

  it("does not send SMS when the push was opened", () => {
    expect(planDispatch(input([sentPush(600, { pushOpened: true })]))).toEqual(nothing);
  });

  it("does not send a second SMS", () => {
    expect(planDispatch(input([sentPush(600, { smsSent: true })]))).toEqual(nothing);
  });

  it("does not fall back when no push was sent", () => {
    expect(planDispatch(input([sentPush(600, { pushSent: false, smsSent: true })]))).toEqual(nothing);
  });

  it("sends SMS at once when the push failed", () => {
    expect(planDispatch(input([sentPush(5, { pushFailed: true })]))).toEqual({ ...nothing, fallback: ["o1"] });
  });

  it("uses the school's delay", () => {
    const quick = input([sentPush(30)]);
    expect(planDispatch({ ...quick, config: { ...quick.config, smsFallbackDelaySeconds: 30 } }).fallback).toEqual(["o1"]);
  });
});

describe("planDispatch: quiet hours", () => {
  it("sends nothing in quiet hours", () => {
    expect(planDispatch(input([offer(), offer({ id: "o2", hasApp: false })], { now: EVENING }))).toEqual(nothing);
  });

  it("holds the fallback in quiet hours too", () => {
    const late = offer({ status: "sent", sentAt: "2026-11-18T19:58:00.000Z", pushSent: true });
    expect(planDispatch(input([late], { now: EVENING }))).toEqual(nothing);
  });

  it("sends critical shifts in quiet hours only when the school allows it", () => {
    const critical = [offer({ urgency: "critical" })];
    expect(planDispatch(input(critical, { now: EVENING }))).toEqual(nothing);
    const allowed = input(critical, { now: EVENING });
    allowed.config = { ...allowed.config, quietHours: { ...allowed.config.quietHours, allowCritical: true } };
    expect(planDispatch(allowed).send).toEqual([{ offerId: "o1", channels: ["push", "sms"] }]);
  });
});

describe("planDispatch: the kill switch", () => {
  it("sends nothing at all when dispatch is off", () => {
    const off = input([offer(), offer({ id: "o2", hasApp: false }), sentPush(600, { id: "o3" })]);
    off.config = { ...off.config, dispatchEnabled: false };
    expect(planDispatch(off)).toEqual(nothing);
  });
});

describe("planDispatch: maxSmsPerDay", () => {
  it("sends SMS up to the cap, in the order given", () => {
    const offers = [offer({ id: "a", hasApp: false }), offer({ id: "b", hasApp: false }), offer({ id: "c", hasApp: false })];
    expect(planDispatch(input(offers, { smsSentToday: 8, config: { ...input([]).config, maxSmsPerDay: 10 } }))).toEqual({
      send: [
        { offerId: "a", channels: ["sms"] },
        { offerId: "b", channels: ["sms"] },
      ],
      fallback: [],
      smsCapReached: true,
    });
  });

  it("still sends the push when the SMS is held back", () => {
    const plan = planDispatch(input([offer({ urgency: "urgent" })], { smsSentToday: 200 }));
    expect(plan).toEqual({ send: [{ offerId: "o1", channels: ["push"] }], fallback: [], smsCapReached: true });
  });

  it("holds the fallback at the cap", () => {
    expect(planDispatch(input([sentPush(600)], { smsSentToday: 200 }))).toEqual({ ...nothing, smsCapReached: true });
  });

  it("counts first messages and fallbacks against the same cap", () => {
    const offers = [sentPush(600, { id: "a" }), offer({ id: "b", hasApp: false })];
    const plan = planDispatch(input(offers, { smsSentToday: 199 }));
    expect(plan).toEqual({ send: [], fallback: ["a"], smsCapReached: true });
  });

  it("does not report the cap when no SMS was held back", () => {
    expect(planDispatch(input([offer()], { smsSentToday: 200 })).smsCapReached).toBe(false);
  });

  it("does not spend the cap on offers that wait for quiet hours or the delay", () => {
    const offers = [sentPush(10, { id: "waiting" }), offer({ id: "now", hasApp: false })];
    const plan = planDispatch(input(offers, { smsSentToday: 199 }));
    expect(plan).toEqual({ send: [{ offerId: "now", channels: ["sms"] }], fallback: [], smsCapReached: false });
  });
});
