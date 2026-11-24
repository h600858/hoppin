import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { docRef, shiftEvents } from "../data/collections";
import { readDoc, readQuery } from "../data/docs";
import { IllegalTransitionError } from "../domain/transitions";
import { offer } from "../testing/builders";
import { put, testDb } from "../testing/emulator";
import { shift } from "../testing/matching_builders";
import { transitionOffer, transitionShift } from "./transition";

const t = testDb("transition");
const { db } = t;
const NOW = "2026-11-19T05:40:00.000Z";

beforeEach(() => t.clear());
afterAll(() => t.close());

async function changeShift(to: "claimed" | "completed") {
  return db.runTransaction(async (tx) => {
    const current = await readDoc("shift", docRef(db, "shift", "s1"), tx);
    transitionShift(
      tx,
      db,
      current!,
      { to, actor: "substitute", actorId: "sub-kari", offerId: "s1_sub-kari", cause: "claim" },
      NOW,
    );
  });
}

describe("transitionShift", () => {
  it("writes the new status and one event", async () => {
    await put(db, "shift", "s1", shift({ status: "offering" }));
    await changeShift("claimed");

    expect((await readDoc("shift", docRef(db, "shift", "s1")))!.data.status).toBe("claimed");
    const events = await readQuery("shiftEvent", shiftEvents(db, "s1"));
    expect(events).toHaveLength(1);
    expect(events[0]!.data).toMatchObject({ from: "offering", to: "claimed", cause: "claim", at: NOW });
  });

  it("rejects an illegal change and writes nothing", async () => {
    await put(db, "shift", "s1", shift({ status: "offering" }));
    await expect(changeShift("completed")).rejects.toThrow(IllegalTransitionError);

    expect((await readDoc("shift", docRef(db, "shift", "s1")))!.data.status).toBe("offering");
    expect(await readQuery("shiftEvent", shiftEvents(db, "s1"))).toHaveLength(0);
  });
});

describe("transitionOffer", () => {
  it("writes the new status", async () => {
    await put(db, "offer", "o1", offer());
    await db.runTransaction(async (tx) => {
      const current = await readDoc("offer", docRef(db, "offer", "o1"), tx);
      transitionOffer(tx, db, current!, { to: "declined", set: { respondedAt: NOW } });
    });
    const after = await readDoc("offer", docRef(db, "offer", "o1"));
    expect(after!.data).toMatchObject({ status: "declined", respondedAt: NOW });
  });

  it("rejects an illegal change and writes nothing", async () => {
    await put(db, "offer", "o1", offer({ status: "declined" }));
    const attempt = db.runTransaction(async (tx) => {
      const current = await readDoc("offer", docRef(db, "offer", "o1"), tx);
      transitionOffer(tx, db, current!, { to: "accepted" });
    });
    await expect(attempt).rejects.toThrow(IllegalTransitionError);
    expect((await readDoc("offer", docRef(db, "offer", "o1")))!.data.status).toBe("declined");
  });
});
