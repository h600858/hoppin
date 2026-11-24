import type { Assignment, Offer } from "../generated/types";

// Builders for documents the matching builders do not cover. Like those,
// each returns a valid document so a test only spells out what it changes.
// The shift and substitute builders are in matching_builders.ts.

/** A sent offer to sub-kari on shift s1, open until 06:00 UTC. */
export function offer(overrides: Partial<Offer> = {}): Offer {
  return {
    tenantId: "fjellvik",
    schoolId: "bjorkelia",
    shiftId: "s1",
    substituteId: "sub-kari",
    decisionId: "s1_1",
    wave: 1,
    score: 80,
    reasons: [],
    channel: "push",
    status: "sent",
    createdAt: "2026-11-19T05:30:00.000Z",
    sentAt: "2026-11-19T05:30:00.000Z",
    expiresAt: "2026-11-19T06:00:00.000Z",
    respondedAt: null,
    ...overrides,
  };
}

/** A confirmed assignment for sub-kari on shift s1. */
export function assignment(overrides: Partial<Assignment> = {}): Assignment {
  return {
    tenantId: "fjellvik",
    schoolId: "bjorkelia",
    shiftId: "s1",
    substituteId: "sub-kari",
    offerId: "s1_sub-kari",
    source: "offer",
    startsAt: "2026-11-19T07:30:00.000Z",
    endsAt: "2026-11-19T09:00:00.000Z",
    confirmedAt: "2026-11-19T05:41:00.000Z",
    cancelledAt: null,
    attended: null,
    feedback: null,
    ...overrides,
  };
}
