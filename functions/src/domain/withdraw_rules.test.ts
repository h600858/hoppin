import { describe, expect, it } from "vitest";
import type { Absence, Shift } from "../generated/types";
import { shift } from "../testing/matching_builders";
import { decideWithdraw, type WithdrawFacts } from "./withdraw_rules";

const NOW = "2026-11-19T06:00:00.000Z";

function absence(overrides: Partial<Absence> = {}): Absence {
  return {
    tenantId: "fjellvik",
    schoolId: "bjorkelia",
    staffId: "staff-5a",
    startsAt: "2026-11-18T23:00:00.000Z",
    endsAt: "2026-11-20T23:00:00.000Z",
    comment: null,
    substituteNote: null,
    source: "staff",
    status: "active",
    reportedAt: "2026-11-18T19:00:00.000Z",
    reportedBy: "staff-5a",
    ...overrides,
  };
}

const ANNE = { tenantId: "fjellvik", schoolIds: ["bjorkelia"], staffId: "staff-5a", admin: false };
const REKTOR = { ...ANNE, staffId: "staff-rektor", admin: true };

function facts(shifts: [string, Partial<Shift>][], overrides: Partial<WithdrawFacts> = {}): WithdrawFacts {
  return {
    absenceId: "abs-1",
    absence: absence(),
    shifts: shifts.map(([id, s]) => ({ id, data: shift(s) })),
    caller: ANNE,
    now: NOW,
    ...overrides,
  };
}

describe("decideWithdraw", () => {
  it("withdraws the shifts that are still looking for a substitute", () => {
    const decision = decideWithdraw(
      facts([
        ["thursday", { status: "offering" }],
        ["friday", { status: "pending", startsAt: "2026-11-20T07:30:00.000Z", endsAt: "2026-11-20T09:00:00.000Z" }],
      ]),
    );
    expect(decision).toEqual({ kind: "withdraw", withdrawShiftIds: ["friday", "thursday"], needAdminShiftIds: [] });
  });

  it("leaves a shift a substitute has, and asks an admin", () => {
    for (const status of ["claimed", "confirmed", "manually_assigned"] as const) {
      expect(decideWithdraw(facts([["thursday", { status, assignedSubstituteId: "sub-kari" }]]))).toEqual({
        kind: "withdraw",
        withdrawShiftIds: [],
        needAdminShiftIds: ["thursday"],
      });
    }
  });

  it("does not bother the admin about a shift that has ended", () => {
    const ended = facts([["thursday", { status: "confirmed" }]], { now: "2026-11-19T09:00:00.000Z" });
    expect(decideWithdraw(ended)).toEqual({ kind: "withdraw", withdrawShiftIds: [], needAdminShiftIds: [] });
  });

  it("withdraws an escalated shift, so its escalation closes (step 8B)", () => {
    expect(decideWithdraw(facts([["a", { status: "escalated" }]]))).toEqual({
      kind: "withdraw",
      withdrawShiftIds: ["a"],
      needAdminShiftIds: [],
    });
  });

  it("leaves closed shifts alone", () => {
    const decision = decideWithdraw(
      facts([
        ["b", { status: "withdrawn" }],
        ["c", { status: "completed" }],
        ["d", { status: "unfilled" }],
        ["e", { status: "cancelled" }],
      ]),
    );
    expect(decision).toEqual({ kind: "withdraw", withdrawShiftIds: [], needAdminShiftIds: [] });
  });

  it("lets the admin at the school withdraw for someone", () => {
    expect(decideWithdraw(facts([["thursday", { status: "pending" }]], { caller: REKTOR })).kind).toBe("withdraw");
  });

  it("refuses colleagues, admins at other schools and other tenants, and a missing absence alike", () => {
    const refused = { kind: "refuse" };
    expect(decideWithdraw(facts([], { caller: { ...ANNE, staffId: "staff-6a" } }))).toEqual(refused);
    expect(decideWithdraw(facts([], { caller: { ...REKTOR, schoolIds: ["nordli"] } }))).toEqual(refused);
    expect(decideWithdraw(facts([], { caller: { ...REKTOR, tenantId: "sorby" } }))).toEqual(refused);
    expect(decideWithdraw(facts([], { absence: null }))).toEqual(refused);
  });

  it("refuses a colleague for a need without a person (vacant position)", () => {
    expect(decideWithdraw(facts([], { absence: absence({ staffId: null }) }))).toEqual({ kind: "refuse" });
    expect(decideWithdraw(facts([], { absence: absence({ staffId: null }), caller: REKTOR })).kind).toBe("withdraw");
  });

  it("is harmless twice", () => {
    expect(decideWithdraw(facts([["thursday", { status: "withdrawn" }]], { absence: absence({ status: "withdrawn" }) }))).toEqual({
      kind: "already_withdrawn",
    });
  });
});
