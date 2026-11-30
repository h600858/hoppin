import { describe, expect, it } from "vitest";
import { offer } from "../testing/builders";
import { shift } from "../testing/matching_builders";
import { validate } from "../schema/validate";
import { IllegalTransitionError, planOfferTransition, planShiftCreation, planShiftTransition } from "./transitions";

const NOW = "2026-11-19T05:40:00.000Z";

describe("planShiftTransition", () => {
  it("changes status, applies the allowed fields and describes the event", () => {
    const { shift: next, event } = planShiftTransition(
      "s1",
      shift({ status: "offering" }),
      {
        to: "claimed",
        actor: "substitute",
        actorId: "sub-kari",
        offerId: "s1_sub-kari",
        cause: "claim",
        set: { assignedSubstituteId: "sub-kari", assignedAt: NOW },
      },
      NOW,
    );
    expect(next.status).toBe("claimed");
    expect(next.assignedSubstituteId).toBe("sub-kari");
    expect(next.assignedAt).toBe(NOW);
    expect(next.lessons[0]!.className).toBe("5A");
    expect(event).toEqual({
      tenantId: "fjellvik",
      schoolId: "bjorkelia",
      shiftId: "s1",
      from: "offering",
      to: "claimed",
      at: NOW,
      actor: "substitute",
      actorId: "sub-kari",
      offerId: "s1_sub-kari",
      cause: "claim",
    });
  });

  it("gives documents that pass the schemas", () => {
    const { shift: next, event } = planShiftTransition(
      "s1",
      shift({ status: "pending" }),
      { to: "offering", actor: "system", actorId: null, offerId: null, cause: "matching", set: { deadlineAt: NOW } },
      NOW,
    );
    expect(validate("shift", next).ok).toBe(true);
    expect(validate("shiftEvent", event).ok).toBe(true);
  });

  it("rejects an illegal transition and names it", () => {
    const change = { to: "completed", actor: "system", actorId: null, offerId: null, cause: "x" } as const;
    expect(() => planShiftTransition("s1", shift({ status: "offering" }), change, NOW)).toThrow(
      new IllegalTransitionError("shift", "s1", "offering", "completed"),
    );
  });

  it("does not allow staying in the same status", () => {
    const change = { to: "offering", actor: "system", actorId: null, offerId: null, cause: "x" } as const;
    expect(() => planShiftTransition("s1", shift({ status: "offering" }), change, NOW)).toThrow(IllegalTransitionError);
  });

  it("does not change the input", () => {
    const current = shift({ status: "offering" });
    planShiftTransition("s1", current, { to: "escalated", actor: "system", actorId: null, offerId: null, cause: "deadline" }, NOW);
    expect(current.status).toBe("offering");
  });
});

describe("planOfferTransition", () => {
  it("changes status and the allowed fields", () => {
    const next = planOfferTransition("o1", offer(), { to: "accepted", set: { respondedAt: NOW } });
    expect(next.status).toBe("accepted");
    expect(next.respondedAt).toBe(NOW);
    expect(validate("offer", next).ok).toBe(true);
  });

  it("rejects an illegal transition", () => {
    expect(() => planOfferTransition("o1", offer({ status: "queued" }), { to: "accepted" })).toThrow(
      IllegalTransitionError,
    );
    expect(() => planOfferTransition("o1", offer({ status: "undone" }), { to: "accepted" })).toThrow(
      IllegalTransitionError,
    );
  });
});

describe("planShiftCreation", () => {
  const creation = { actor: "system", actorId: null, cause: "absence_reported" } as const;

  it("describes the first event, from null to pending", () => {
    const event = planShiftCreation("s1", shift({ status: "pending" }), creation, NOW);
    expect(event).toMatchObject({ shiftId: "s1", from: null, to: "pending", actor: "system", cause: "absence_reported" });
    expect(validate("shiftEvent", event).ok).toBe(true);
  });

  it("refuses a new shift that does not start as pending", () => {
    expect(() => planShiftCreation("s1", shift({ status: "offering" }), creation, NOW)).toThrow(IllegalTransitionError);
  });
});
