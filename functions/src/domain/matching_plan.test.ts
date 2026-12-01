import { describe, expect, it } from "vitest";
import { match } from "../matching";
import { validate } from "../schema/validate";
import { candidate, input, NOW, shift, substitute, toFill } from "../testing/matching_builders";
import { initialChannel, planMatchingWrites } from "./matching_plan";

const HASH = "a".repeat(64);
/** No quiet hours, so the deadline counts from NOW. */
const NO_QUIET = { start: "00:00", end: "00:00", allowCritical: false };
const CONTEXT = { inputHash: HASH, actor: "admin", actorId: "staff-rektor", quietHours: NO_QUIET } as const;

function planFor(overrides: Parameters<typeof input>[0] = {}) {
  const matchingInput = input(overrides);
  return planMatchingWrites(matchingInput, match(matchingInput), CONTEXT);
}

describe("planMatchingWrites", () => {
  it("writes a decision, queued offers and pending -> offering for the first wave", () => {
    const plan = planFor({
      shifts: [toFill("s1", { shift: shift({ status: "pending" }) })],
      candidates: [candidate("sub-a"), candidate("sub-b")],
    });
    expect(plan.runId).toBe("a".repeat(20));
    const [s1] = plan.shifts;
    expect(s1!.decision.id).toBe("s1_1");
    expect(s1!.decision.data).toMatchObject({ runId: plan.runId, inputHash: HASH, wave: 1, createdAt: NOW });
    expect(s1!.offers.map((o) => o.id).sort()).toEqual(["s1_sub-a", "s1_sub-b"]);
    expect(s1!.offers[0]!.data).toMatchObject({ status: "queued", decisionId: "s1_1", sentAt: null, respondedAt: null });
    expect(s1!.transition).toMatchObject({ to: "offering", actor: "admin", actorId: "staff-rektor", cause: "matching" });
  });

  it("sets the deadline from the wave table and lets every offer expire with it", () => {
    // NOW is 06:00 local and the shift starts 08:30, so it is normal: deadline 30 minutes.
    const plan = planFor({ shifts: [toFill("s1", { shift: shift({ status: "pending" }) })] });
    const deadline = "2026-11-19T05:30:00.000Z";
    expect(plan.shifts[0]!.transition!.set).toEqual({ deadlineAt: deadline });
    expect(plan.shifts[0]!.offers.every((o) => o.data.expiresAt === deadline)).toBe(true);
  });

  it("counts the deadline from the end of quiet hours", () => {
    // NOW is 06:00 local, inside 21:00 to 06:30. Normal: 30 minutes from 06:30.
    const matchingInput = input({ shifts: [toFill("s1", { shift: shift({ status: "pending" }) })] });
    const plan = planMatchingWrites(matchingInput, match(matchingInput), {
      ...CONTEXT,
      quietHours: { start: "21:00", end: "06:30", allowCritical: false },
    });
    expect(plan.shifts[0]!.transition!.set).toEqual({ deadlineAt: "2026-11-19T06:00:00.000Z" });
  });

  it("keeps the existing deadline in a later wave and does not change status", () => {
    const deadlineAt = "2026-11-19T05:20:00.000Z";
    const plan = planFor({ shifts: [toFill("s1", { wave: 2, shift: shift({ status: "offering", deadlineAt }) })] });
    expect(plan.shifts[0]!.decision.id).toBe("s1_2");
    expect(plan.shifts[0]!.transition).toBeNull();
    expect(plan.shifts[0]!.offers[0]!.data).toMatchObject({ wave: 2, expiresAt: deadlineAt });
  });

  it("logs the decision and starts the deadline also when nobody qualifies", () => {
    const plan = planFor({
      shifts: [toFill("s1", { shift: shift({ status: "pending" }) })],
      candidates: [candidate("sub-a", { substitute: substitute({ status: "left" }) })],
    });
    expect(plan.shifts[0]!.offers).toEqual([]);
    expect(plan.shifts[0]!.transition).toMatchObject({ to: "offering", set: { deadlineAt: "2026-11-19T05:30:00.000Z" } });
    expect(plan.shifts[0]!.decision.data.candidates[0]).toMatchObject({ substituteId: "sub-a", excludedBy: "inactive" });
  });

  it("gives someone asked before on the shift an offer with its own ID (step 8B)", () => {
    const matchingInput = input({
      shifts: [toFill("s1", { wave: 3, shift: shift({ status: "offering", deadlineAt: "2026-11-19T05:20:00.000Z" }) })],
      candidates: [candidate("sub-a"), candidate("sub-b")],
    });
    const plan = planMatchingWrites(matchingInput, match(matchingInput), {
      ...CONTEXT,
      previouslyOffered: { s1: ["sub-a"] },
    });
    expect(plan.shifts[0]!.offers.map((o) => o.id).sort()).toEqual(["s1_sub-a_w3", "s1_sub-b"]);
  });

  it("gives every offer short Norwegian reasons from the engine", () => {
    const plan = planFor();
    const reasons = plan.shifts[0]!.offers[0]!.data.reasons;
    expect(reasons.length).toBeGreaterThan(0);
    expect(reasons.length).toBeLessThanOrEqual(3);
  });

  it("only produces documents that pass the schemas", () => {
    const plan = planFor({
      shifts: [toFill("s1", { shift: shift({ status: "pending" }) }), toFill("s2", { shift: shift({ className: "5B" }) })],
      candidates: [candidate("sub-a"), candidate("sub-b"), candidate("sub-c")],
    });
    for (const s of plan.shifts) {
      expect(validate("decision", s.decision.data)).toEqual({ ok: true, value: s.decision.data });
      for (const o of s.offers) {
        expect(validate("offer", o.data)).toEqual({ ok: true, value: o.data });
      }
    }
  });
});

describe("initialChannel", () => {
  it("uses SMS for a substitute without the app", () => {
    expect(initialChannel(substitute({ authUid: null }))).toBe("sms");
  });

  it("follows the preference for app users, with both starting on push", () => {
    const prefs = substitute().preferences;
    expect(initialChannel(substitute({ authUid: "u1", preferences: { ...prefs, notificationChannel: "push" } }))).toBe("push");
    expect(initialChannel(substitute({ authUid: "u1", preferences: { ...prefs, notificationChannel: "both" } }))).toBe("push");
    expect(initialChannel(substitute({ authUid: "u1", preferences: { ...prefs, notificationChannel: "sms" } }))).toBe("sms");
  });
});
