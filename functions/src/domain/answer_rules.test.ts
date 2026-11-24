import { describe, expect, it } from "vitest";
import type { Offer, Shift } from "../generated/types";
import { offer } from "../testing/builders";
import { shift } from "../testing/matching_builders";
import { type AnswerFacts, decideClaim, decideConfirm, decideDecline, decideUndo, undoUntil } from "./answer_rules";

const NOW = "2026-11-19T05:40:00.000Z";
const IN_A_MINUTE = "2026-11-19T05:41:00.000Z";

function facts(o: Partial<Offer> | null, s: Partial<Shift> | null, extra: Partial<AnswerFacts> = {}): AnswerFacts {
  return {
    offer: o === null ? null : offer(o),
    shift: s === null ? null : shift(s),
    substituteId: "sub-kari",
    now: NOW,
    undoWindowSeconds: 60,
    ...extra,
  };
}

const claimedByKari = { status: "claimed", assignedSubstituteId: "sub-kari", assignedAt: NOW } as const;
const acceptedAtNow = { status: "accepted", respondedAt: NOW } as const;

describe("undoUntil", () => {
  it("adds the window to the time of the yes", () => {
    expect(undoUntil(NOW, 60)).toBe(IN_A_MINUTE);
  });
});

describe("decideClaim", () => {
  it("accepts a sent offer on an offering shift, with the undo window from now", () => {
    expect(decideClaim(facts({}, { status: "offering" }))).toEqual({ kind: "accept", undoUntil: IN_A_MINUTE });
  });

  it("uses the school's undo window", () => {
    expect(decideClaim(facts({}, { status: "offering" }, { undoWindowSeconds: 0 }))).toEqual({
      kind: "accept",
      undoUntil: NOW,
    });
  });

  it("says ikke_din for someone else's offer and for a missing one, the same way", () => {
    expect(decideClaim(facts({ substituteId: "sub-per" }, { status: "offering" }))).toEqual({
      kind: "reject",
      reason: "ikke_din",
    });
    expect(decideClaim(facts(null, null))).toEqual({ kind: "reject", reason: "ikke_din" });
  });

  it("says allerede_tatt when someone else was first (rule 5)", () => {
    const taken = { status: "claimed", assignedSubstituteId: "sub-per" } as const;
    expect(decideClaim(facts({}, taken))).toEqual({ kind: "reject", reason: "allerede_tatt" });
    expect(decideClaim(facts({}, { ...taken, status: "confirmed" }))).toEqual({ kind: "reject", reason: "allerede_tatt" });
    expect(decideClaim(facts({ status: "superseded" }, taken))).toEqual({ kind: "reject", reason: "allerede_tatt" });
  });

  it("marks the offer expired when the answer comes at or after expiresAt", () => {
    expect(decideClaim(facts({}, { status: "offering" }, { now: "2026-11-19T06:00:00.000Z" }))).toEqual({
      kind: "expire",
    });
  });

  it("checks expiry before the shift, so a late yes is told utloept and not allerede_tatt", () => {
    expect(
      decideClaim(facts({}, { status: "claimed", assignedSubstituteId: "sub-per" }, { now: "2026-11-19T06:00:01.000Z" })),
    ).toEqual({ kind: "expire" });
  });

  it("says utloept for offers that are not open", () => {
    for (const status of ["queued", "declined", "expired", "withdrawn", "undone"] as const) {
      expect(decideClaim(facts({ status }, { status: "offering" }))).toEqual({ kind: "reject", reason: "utloept" });
    }
  });

  it("says utloept when the shift is gone: withdrawn, escalated or missing", () => {
    expect(decideClaim(facts({}, { status: "withdrawn" }))).toEqual({ kind: "reject", reason: "utloept" });
    expect(decideClaim(facts({}, { status: "escalated" }))).toEqual({ kind: "reject", reason: "utloept" });
    expect(decideClaim(facts({}, null))).toEqual({ kind: "reject", reason: "utloept" });
  });

  it("answers ok again for the one who has it, with the original undo window", () => {
    const later = { now: "2026-11-19T05:40:30.000Z" };
    expect(decideClaim(facts(acceptedAtNow, claimedByKari, later))).toEqual({
      kind: "already_yours",
      undoUntil: IN_A_MINUTE,
    });
  });

  it("does not answer ok for an accepted offer whose shift moved on", () => {
    expect(decideClaim(facts(acceptedAtNow, { status: "offering" }))).toEqual({ kind: "reject", reason: "utloept" });
  });
});

describe("decideUndo", () => {
  it("undoes within the window", () => {
    expect(decideUndo(facts(acceptedAtNow, claimedByKari, { now: "2026-11-19T05:40:59.999Z" }))).toEqual({ kind: "undo" });
  });

  it("refuses at and after the end of the window", () => {
    expect(decideUndo(facts(acceptedAtNow, claimedByKari, { now: IN_A_MINUTE }))).toEqual({
      kind: "refuse",
      why: "too_late",
    });
  });

  it("is harmless twice", () => {
    expect(decideUndo(facts({ status: "undone", respondedAt: NOW }, { status: "offering" }))).toEqual({
      kind: "already_undone",
    });
  });

  it("refuses someone else's offer, an offer that was never accepted, and a confirmed shift", () => {
    expect(decideUndo(facts({ ...acceptedAtNow, substituteId: "sub-per" }, claimedByKari)).kind).toBe("refuse");
    expect(decideUndo(facts({}, { status: "offering" }))).toEqual({ kind: "refuse", why: "not_accepted" });
    expect(decideUndo(facts(acceptedAtNow, { ...claimedByKari, status: "confirmed" }))).toEqual({
      kind: "refuse",
      why: "not_claimed",
    });
  });
});

describe("decideConfirm", () => {
  const system = { substituteId: null };

  it("confirms when the undo window is over", () => {
    expect(decideConfirm(facts(acceptedAtNow, claimedByKari, { ...system, now: IN_A_MINUTE }))).toEqual({
      kind: "confirm",
    });
  });

  it("waits while the window is open", () => {
    expect(decideConfirm(facts(acceptedAtNow, claimedByKari, system))).toEqual({
      kind: "too_early",
      undoUntil: IN_A_MINUTE,
    });
  });

  it("does nothing twice, and nothing after an undo", () => {
    const confirmed = { ...claimedByKari, status: "confirmed" } as const;
    expect(decideConfirm(facts(acceptedAtNow, confirmed, { ...system, now: IN_A_MINUTE }))).toEqual({
      kind: "already_confirmed",
    });
    expect(decideConfirm(facts({ status: "undone", respondedAt: NOW }, { status: "offering" }, system))).toEqual({
      kind: "not_claimed",
    });
  });

  it("does not confirm someone else's claim with this offer", () => {
    const other = { ...claimedByKari, assignedSubstituteId: "sub-per" };
    expect(decideConfirm(facts(acceptedAtNow, other, { ...system, now: IN_A_MINUTE }))).toEqual({ kind: "not_claimed" });
  });
});

describe("decideDecline", () => {
  it("declines a sent offer", () => {
    expect(decideDecline(facts({}, null))).toEqual({ kind: "decline" });
  });

  it("is harmless on an offer that is already closed", () => {
    for (const status of ["queued", "declined", "expired", "superseded", "withdrawn", "undone"] as const) {
      expect(decideDecline(facts({ status }, null))).toEqual({ kind: "nothing_to_do" });
    }
  });

  it("refuses someone else's offer and turning a yes into a no", () => {
    expect(decideDecline(facts({ substituteId: "sub-per" }, null))).toEqual({ kind: "refuse", why: "not_yours" });
    expect(decideDecline(facts(null, null))).toEqual({ kind: "refuse", why: "not_yours" });
    expect(decideDecline(facts(acceptedAtNow, null))).toEqual({ kind: "refuse", why: "accepted" });
  });
});
