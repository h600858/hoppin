import { describe, expect, it } from "vitest";
import { type AlertInput, type AlertRecipient, planEscalationAlerts } from "./escalation_alerts";

// 07:00 local on Thursday 19 November 2026 (06:00 UTC).
const NOW = "2026-11-19T06:00:00.000Z";

const rektor = (overrides: Partial<AlertRecipient> = {}): AlertRecipient => ({
  staffId: "staff-rektor",
  hasApp: true,
  pushSentAt: null,
  pushFailed: false,
  pushOpened: false,
  smsSent: false,
  ...overrides,
});

function input(recipients: AlertRecipient[], overrides: Partial<AlertInput> = {}): AlertInput {
  return {
    now: NOW,
    timeZone: "Europe/Oslo",
    config: {
      dispatchEnabled: true,
      quietHours: { start: "21:00", end: "06:30", allowCritical: false },
      smsFallbackDelaySeconds: 120,
    },
    urgency: "urgent",
    shiftEndsAt: "2026-11-19T13:00:00.000Z",
    recipients,
    ...overrides,
  };
}

const ago = (seconds: number) => new Date(Date.parse(NOW) - seconds * 1000).toISOString();

describe("planEscalationAlerts", () => {
  it("sends push to everyone with the app at once, SMS to those without", () => {
    const plan = planEscalationAlerts(input([rektor(), rektor({ staffId: "staff-inspektor", hasApp: false })]));
    expect(plan).toEqual({ push: ["staff-rektor"], sms: ["staff-inspektor"] });
  });

  it("sends SMS when the push is not opened within two minutes", () => {
    expect(planEscalationAlerts(input([rektor({ pushSentAt: ago(119) })]))).toEqual({ push: [], sms: [] });
    expect(planEscalationAlerts(input([rektor({ pushSentAt: ago(120) })]))).toEqual({ push: [], sms: ["staff-rektor"] });
  });

  it("sends no SMS when the push was opened, or the SMS already went", () => {
    expect(planEscalationAlerts(input([rektor({ pushSentAt: ago(600), pushOpened: true })]))).toEqual({ push: [], sms: [] });
    expect(planEscalationAlerts(input([rektor({ pushSentAt: ago(600), smsSent: true })]))).toEqual({ push: [], sms: [] });
    expect(planEscalationAlerts(input([rektor({ hasApp: false, smsSent: true })]))).toEqual({ push: [], sms: [] });
  });

  it("sends SMS at once when the push failed", () => {
    expect(planEscalationAlerts(input([rektor({ pushSentAt: ago(5), pushFailed: true })])).sms).toEqual(["staff-rektor"]);
  });

  it("sends nothing with the kill switch off, in quiet hours, or after the shift", () => {
    const off = input([rektor()]);
    off.config = { ...off.config, dispatchEnabled: false };
    expect(planEscalationAlerts(off)).toEqual({ push: [], sms: [] });
    expect(planEscalationAlerts(input([rektor()], { now: "2026-11-18T21:00:00.000Z" }))).toEqual({ push: [], sms: [] });
    expect(planEscalationAlerts(input([rektor()], { now: "2026-11-19T13:00:00.000Z" }))).toEqual({ push: [], sms: [] });
  });
});
