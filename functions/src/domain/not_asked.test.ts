import { describe, expect, it } from "vitest";
import type { DecisionCandidate } from "../generated/types";
import { NOT_PICKED, whyNotAsked } from "./not_asked";

const me = (overrides: Partial<DecisionCandidate> = {}): DecisionCandidate => ({
  substituteId: "sub-kari",
  excludedBy: null,
  score: 50,
  components: null,
  selected: false,
  ...overrides,
});
const other: DecisionCandidate = { substituteId: "sub-per", excludedBy: null, score: 80, components: null, selected: true };

const decision = (shiftId: string, wave: number, createdAt: string, candidates: DecisionCandidate[]) => ({
  shiftId,
  wave,
  createdAt,
  candidates,
});

describe("whyNotAsked", () => {
  it("gives the filter's text, or that others fitted better", () => {
    const result = whyNotAsked(
      [
        decision("s1", 1, "2026-11-17T05:30:00.000Z", [me({ excludedBy: "time_collision", score: null }), other]),
        decision("s2", 1, "2026-11-18T05:30:00.000Z", [me(), other]),
      ],
      "sub-kari",
      new Set(),
    );
    expect(result).toEqual([
      { shiftId: "s2", decidedAt: "2026-11-18T05:30:00.000Z", why: NOT_PICKED },
      { shiftId: "s1", decidedAt: "2026-11-17T05:30:00.000Z", why: "Er opptatt i tidsrommet" },
    ]);
  });

  it("uses the latest wave for each shift", () => {
    const result = whyNotAsked(
      [
        decision("s1", 1, "2026-11-17T05:30:00.000Z", [me({ excludedBy: "open_offer", score: null })]),
        decision("s1", 2, "2026-11-17T05:40:00.000Z", [me()]),
      ],
      "sub-kari",
      new Set(),
    );
    expect(result).toEqual([{ shiftId: "s1", decidedAt: "2026-11-17T05:40:00.000Z", why: NOT_PICKED }]);
  });

  it("leaves out shifts she was asked for, and shifts she was never considered for", () => {
    const result = whyNotAsked(
      [decision("asked", 1, "2026-11-17T05:30:00.000Z", [me()]), decision("other", 1, "2026-11-17T05:30:00.000Z", [other])],
      "sub-kari",
      new Set(["asked"]),
    );
    expect(result).toEqual([]);
  });

  it("never tells about the other candidates", () => {
    const result = whyNotAsked([decision("s1", 1, "2026-11-17T05:30:00.000Z", [me(), other])], "sub-kari", new Set());
    expect(JSON.stringify(result)).not.toContain("sub-per");
  });
});
