import { describe, expect, it } from "vitest";
import { NOW, shift } from "../testing/matching_builders";
import { isOpenForMatching } from "./load_matching_input";

describe("isOpenForMatching", () => {
  it("takes pending shifts that have not ended", () => {
    expect(isOpenForMatching(shift({ status: "pending" }), NOW)).toBe(true);
  });

  it("takes offering shifts until their deadline", () => {
    expect(isOpenForMatching(shift({ status: "offering", deadlineAt: "2026-11-19T05:30:00.000Z" }), NOW)).toBe(true);
    expect(isOpenForMatching(shift({ status: "offering", deadlineAt: NOW }), NOW)).toBe(false);
  });

  it("skips shifts that have ended, also critical ones", () => {
    expect(isOpenForMatching(shift({ status: "pending", endsAt: NOW }), NOW)).toBe(false);
  });

  it("never takes other statuses", () => {
    for (const status of ["claimed", "confirmed", "escalated", "withdrawn"] as const) {
      expect(isOpenForMatching(shift({ status }), NOW)).toBe(false);
    }
  });
});
