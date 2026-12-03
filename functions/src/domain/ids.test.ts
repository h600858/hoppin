import { describe, expect, it } from "vitest";
import {
  assignmentId,
  callResultId,
  dayOffId,
  decisionId,
  offerId,
  registeredSubstituteId,
  reportedAbsenceId,
  runId,
  sha256,
} from "./ids";

describe("ids", () => {
  it("are built from the parts, so the same thing always gets the same ID", () => {
    expect(offerId("s1", "sub-kari")).toBe("s1_sub-kari");
    expect(decisionId("s1", 2)).toBe("s1_2");
    expect(assignmentId("s1_sub-kari")).toBe("s1_sub-kari");
    expect(dayOffId("sub-kari", "2026-11-19")).toBe("sub-kari_2026-11-19_day");
  });

  it("take the run ID from the start of the input hash", () => {
    const hash = sha256("input");
    expect(hash).toMatch(/^[0-9a-f]{64}$/);
    expect(runId(hash)).toBe(hash.slice(0, 20));
  });

  it("give callResults a fixed length ID that differs per caller", () => {
    expect(callResultId("sub-kari", "key-1")).toMatch(/^[0-9a-f]{64}$/);
    expect(callResultId("sub-kari", "key-1")).toBe(callResultId("sub-kari", "key-1"));
    expect(callResultId("sub-per", "key-1")).not.toBe(callResultId("sub-kari", "key-1"));
  });
});

describe("reportedAbsenceId", () => {
  it("is the same for the same caller and key, and short", () => {
    const id = reportedAbsenceId("staff-5a", "eva-key-0001");
    expect(id).toBe(reportedAbsenceId("staff-5a", "eva-key-0001"));
    expect(id).toMatch(/^abs_[0-9a-f]{20}$/);
    expect(reportedAbsenceId("staff-6a", "eva-key-0001")).not.toBe(id);
  });
});

describe("registeredSubstituteId", () => {
  it("is the same for the same admin and key, and short", () => {
    const id = registeredSubstituteId("staff-rektor", "rektor-key-0002");
    expect(id).toBe(registeredSubstituteId("staff-rektor", "rektor-key-0002"));
    expect(id).toMatch(/^sub_[0-9a-f]{20}$/);
    expect(registeredSubstituteId("staff-inspektor", "rektor-key-0002")).not.toBe(id);
  });
});
