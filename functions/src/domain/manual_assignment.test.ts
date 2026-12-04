import { describe, expect, it } from "vitest";
import { decideManualAssignment, type ManualAssignmentFacts } from "./manual_assignment";

// The fasit for decideManualAssignment (step 8B). The shift is Thursday 19
// November 2026, 08:30 to 14:00 local. It is 07:05 local now.

function facts(overrides: Partial<ManualAssignmentFacts> = {}): ManualAssignmentFacts {
  return {
    shiftStatus: "escalated",
    shiftDate: "2026-11-19",
    shiftEndsAt: "2026-11-19T13:00:00.000Z",
    now: "2026-11-19T06:05:00.000Z",
    inPool: true,
    policeCertificateExpiresOn: "2028-06-30",
    excludedBy: null,
    ...overrides,
  };
}

const ok = { ok: true };

describe("decideManualAssignment", () => {
  it("lets the admin assign a qualified substitute", () => {
    expect(decideManualAssignment(facts())).toEqual(ok);
  });

  // Step 11B: at any time, not only after escalation.
  it.each(["pending", "offering", "escalated", "unfilled"] as const)("assigns when the shift is %s", (shiftStatus) => {
    expect(decideManualAssignment(facts({ shiftStatus }))).toEqual(ok);
  });

  it.each(["confirmed", "completed", "manually_assigned", "cancelled", "withdrawn"] as const)(
    "refuses when the shift is %s",
    (shiftStatus) => {
      expect(decideManualAssignment(facts({ shiftStatus }))).toEqual({ ok: false, refusal: "not_open" });
    },
  );

  it("refuses while a substitute is taking it, in the undo window", () => {
    expect(decideManualAssignment(facts({ shiftStatus: "claimed" }))).toEqual({ ok: false, refusal: "claimed" });
  });

  it("refuses when the shift has ended", () => {
    expect(decideManualAssignment(facts({ now: "2026-11-19T13:00:00.000Z" }))).toEqual({ ok: false, refusal: "ended" });
  });

  it("refuses a substitute outside the school's pool", () => {
    expect(decideManualAssignment(facts({ inPool: false }))).toEqual({ ok: false, refusal: "not_in_pool" });
  });

  it("always requires a police certificate (rule 10)", () => {
    expect(decideManualAssignment(facts({ policeCertificateExpiresOn: null }))).toEqual({
      ok: false,
      refusal: "police_certificate",
    });
  });

  it("requires the certificate to be valid on the day of the shift", () => {
    expect(decideManualAssignment(facts({ policeCertificateExpiresOn: "2026-11-19" }))).toEqual({
      ok: false,
      refusal: "police_certificate",
    });
    expect(decideManualAssignment(facts({ policeCertificateExpiresOn: "2026-11-20" }))).toEqual(ok);
  });

  it("checks the certificate itself, even when the engine let her through", () => {
    expect(decideManualAssignment(facts({ policeCertificateExpiresOn: null, excludedBy: null })).ok).toBe(false);
  });

  it.each(["already_asked", "open_offer"] as const)("lets a phone call overrule %s", (excludedBy) => {
    expect(decideManualAssignment(facts({ excludedBy }))).toEqual(ok);
  });

  it.each([
    "police_certificate",
    "inactive",
    "role",
    "time_collision",
    "class_block",
    "working_time_limit",
    "formal_competence",
  ] as const)("refuses when the engine says %s", (excludedBy) => {
    expect(decideManualAssignment(facts({ excludedBy }))).toEqual({ ok: false, refusal: excludedBy });
  });

  it("checks in this order: status, ended, pool, certificate, filters", () => {
    expect(
      decideManualAssignment(
        facts({ shiftStatus: "withdrawn", now: "2026-11-19T14:00:00.000Z", inPool: false, policeCertificateExpiresOn: null }),
      ),
    ).toEqual({ ok: false, refusal: "not_open" });
    expect(decideManualAssignment(facts({ now: "2026-11-19T14:00:00.000Z", inPool: false }))).toEqual({
      ok: false,
      refusal: "ended",
    });
    expect(decideManualAssignment(facts({ inPool: false, policeCertificateExpiresOn: null }))).toEqual({
      ok: false,
      refusal: "not_in_pool",
    });
    expect(decideManualAssignment(facts({ policeCertificateExpiresOn: null, excludedBy: "time_collision" }))).toEqual({
      ok: false,
      refusal: "police_certificate",
    });
  });
});
