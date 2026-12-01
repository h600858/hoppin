import { describe, expect, it } from "vitest";
import { type AskedOffer, buildEscalation, type RankedCandidate } from "./escalation_package";

// The fasit for buildEscalation (plan 7.7). Thursday 19 November 2026: wave 1
// went out 06:30 local (05:30 UTC), wave 2 at 06:35.

function offer(substituteId: string, overrides: Partial<AskedOffer> = {}): AskedOffer {
  return {
    substituteId,
    wave: 1,
    status: "expired",
    sentAt: "2026-11-19T05:30:00.000Z",
    respondedAt: null,
    ...overrides,
  };
}

function ranked(...ids: string[]): RankedCandidate[] {
  return ids.map((id, i) => ({ substituteId: id, score: 80 - i * 5, reason: `Grunn for ${id}` }));
}

describe("buildEscalation: who was asked", () => {
  it("lists every offer that went out, with what they answered", () => {
    const result = buildEscalation({
      offers: [
        offer("sub-kari", { status: "declined", respondedAt: "2026-11-19T05:33:00.000Z" }),
        offer("sub-ola"),
        offer("sub-nina", { status: "undone", respondedAt: "2026-11-19T05:34:00.000Z" }),
      ],
      ranked: [],
    });
    expect(result.asked).toEqual([
      { substituteId: "sub-kari", wave: 1, sentAt: "2026-11-19T05:30:00.000Z", answer: "declined", respondedAt: "2026-11-19T05:33:00.000Z" },
      { substituteId: "sub-nina", wave: 1, sentAt: "2026-11-19T05:30:00.000Z", answer: "undone", respondedAt: "2026-11-19T05:34:00.000Z" },
      { substituteId: "sub-ola", wave: 1, sentAt: "2026-11-19T05:30:00.000Z", answer: "no_answer", respondedAt: null },
    ]);
  });

  it("counts an offer that expired or was withdrawn after it went out as no answer", () => {
    const result = buildEscalation({
      offers: [offer("sub-a", { status: "expired" }), offer("sub-b", { status: "withdrawn" })],
      ranked: [],
    });
    expect(result.asked.map((a) => a.answer)).toEqual(["no_answer", "no_answer"]);
  });

  it("leaves out offers that never went out", () => {
    const result = buildEscalation({
      offers: [offer("sub-queued", { status: "withdrawn", sentAt: null }), offer("sub-ola")],
      ranked: [],
    });
    expect(result.asked.map((a) => a.substituteId)).toEqual(["sub-ola"]);
  });

  it("lists them in the order they went out, then by wave and ID", () => {
    const result = buildEscalation({
      offers: [
        offer("sub-late", { wave: 2, sentAt: "2026-11-19T05:35:00.000Z" }),
        offer("sub-b"),
        offer("sub-a"),
      ],
      ranked: [],
    });
    expect(result.asked.map((a) => a.substituteId)).toEqual(["sub-a", "sub-b", "sub-late"]);
  });
});

describe("buildEscalation: the suggestions", () => {
  it("takes the five best, ranked from 1", () => {
    const result = buildEscalation({ offers: [], ranked: ranked("s1", "s2", "s3", "s4", "s5", "s6", "s7") });
    expect(result.suggestions).toEqual([
      { substituteId: "s1", rank: 1, score: 80, reason: "Grunn for s1" },
      { substituteId: "s2", rank: 2, score: 75, reason: "Grunn for s2" },
      { substituteId: "s3", rank: 3, score: 70, reason: "Grunn for s3" },
      { substituteId: "s4", rank: 4, score: 65, reason: "Grunn for s4" },
      { substituteId: "s5", rank: 5, score: 60, reason: "Grunn for s5" },
    ]);
  });

  it("never suggests someone who was asked, also one whose offer never went out", () => {
    const result = buildEscalation({
      offers: [offer("s1"), offer("s3", { sentAt: null, status: "withdrawn" })],
      ranked: ranked("s1", "s2", "s3", "s4"),
    });
    expect(result.suggestions.map((s) => [s.substituteId, s.rank])).toEqual([
      ["s2", 1],
      ["s4", 2],
    ]);
  });

  it("gives fewer than five, or none, when there are no more candidates", () => {
    expect(buildEscalation({ offers: [], ranked: ranked("s1", "s2") }).suggestions).toHaveLength(2);
    expect(buildEscalation({ offers: [offer("s1")], ranked: ranked("s1") }).suggestions).toEqual([]);
  });

  it("keeps the order it was given", () => {
    const result = buildEscalation({
      offers: [],
      ranked: [
        { substituteId: "b", score: 50, reason: "x" },
        { substituteId: "a", score: 90, reason: "y" },
      ],
    });
    expect(result.suggestions.map((s) => s.substituteId)).toEqual(["b", "a"]);
  });
});
