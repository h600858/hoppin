import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { collection, docRef, shiftEvents } from "../data/collections";
import { readDoc, readQuery } from "../data/docs";
import { fixedClock } from "../domain/clock";
import { put, seedBjorkelia, testDb } from "../testing/emulator";
import { NOW, shift } from "../testing/matching_builders";
import { runMatching } from "./run_matching";

// Matching on Bjørkelia: three shifts on Thursday morning, the 25 seeded
// substitutes, the seeded configuration. The clock is Thursday 06:00 local.

const t = testDb("run-matching");
const { db } = t;
const deps = { db, clock: fixedClock(new Date(NOW)) };
const admin = { actor: "admin", actorId: "staff-rektor" } as const;

const SHIFTS: Record<string, Parameters<typeof shift>[0]> = {
  "s-5a": { className: "5A", grade: 5, subject: "matematikk" },
  "s-6a": { className: "6A", grade: 6, subject: "norsk" },
  "s-3a": {
    className: "3A",
    grade: 3,
    subject: "engelsk",
    startsAt: "2026-11-19T09:15:00.000Z",
    endsAt: "2026-11-19T10:00:00.000Z",
  },
};

beforeEach(async () => {
  await t.clear();
  await seedBjorkelia(db);
  for (const [id, overrides] of Object.entries(SHIFTS)) {
    await put(db, "shift", id, shift({ status: "pending", ...overrides }));
  }
});
afterAll(() => t.close());

async function offersBy(shiftId: string) {
  return readQuery("offer", collection(db, "offer").where("shiftId", "==", shiftId));
}

describe("runMatching on Bjørkelia", () => {
  it("writes a decision, offers and a status change for every shift", async () => {
    const response = await runMatching(deps, "bjorkelia", admin);

    expect(response.runId).toMatch(/^[0-9a-f]{20}$/);
    expect(response.shifts).toHaveLength(3);
    for (const s of response.shifts) {
      expect(s).toMatchObject({ wave: 1, written: true });
      expect(s.offers).toBeGreaterThan(0);

      const decision = await readDoc("decision", docRef(db, "decision", `${s.shiftId}_1`));
      expect(decision!.data.inputHash).toMatch(/^[0-9a-f]{64}$/);
      expect(decision!.data.runId).toBe(response.runId);
      expect(decision!.data.candidates).toHaveLength(25);

      const after = await readDoc("shift", docRef(db, "shift", s.shiftId));
      expect(after!.data.status).toBe("offering");
      expect(after!.data.deadlineAt).not.toBeNull();

      const events = await readQuery("shiftEvent", shiftEvents(db, s.shiftId));
      expect(events.map((e) => e.data)).toMatchObject([{ from: "pending", to: "offering", actor: "admin", cause: "matching" }]);
    }
  });

  it("never asks one substitute about two shifts in the same run (rule 3)", async () => {
    await runMatching(deps, "bjorkelia", admin);
    const all = await readQuery("offer", collection(db, "offer"));
    const subs = all.map((o) => o.data.substituteId);
    expect(new Set(subs).size).toBe(subs.length);
    expect(all.every((o) => o.data.status === "queued")).toBe(true);
  });

  it("never offers anything to Ola, whose police certificate has expired (rule 10)", async () => {
    await runMatching(deps, "bjorkelia", admin);
    const all = await readQuery("offer", collection(db, "offer"));
    expect(all.some((o) => o.data.substituteId === "sub-ola")).toBe(false);

    const decision = await readDoc("decision", docRef(db, "decision", "s-5a_1"));
    const ola = decision!.data.candidates.find((c) => c.substituteId === "sub-ola");
    expect(ola).toMatchObject({ excludedBy: "police_certificate", selected: false });
  });

  it("runs wave 2 next time, without asking anyone twice", async () => {
    await runMatching(deps, "bjorkelia", admin);
    const firstWave = (await offersBy("s-5a")).map((o) => o.data.substituteId);

    const second = await runMatching(deps, "bjorkelia", admin);
    expect(second.shifts.every((s) => s.wave === 2)).toBe(true);
    expect(await readDoc("decision", docRef(db, "decision", "s-5a_2"))).not.toBeNull();

    const secondWave = (await offersBy("s-5a")).filter((o) => o.data.wave === 2).map((o) => o.data.substituteId);
    expect(secondWave.filter((id) => firstWave.includes(id))).toEqual([]);

    // The shift was already offering, so no new status event.
    expect(await readQuery("shiftEvent", shiftEvents(db, "s-5a"))).toHaveLength(1);
  });

  it("writes each wave once when two runs race", async () => {
    const [a, b] = await Promise.all([
      runMatching(deps, "bjorkelia", admin),
      runMatching(deps, "bjorkelia", admin),
    ]);
    // Both read the same input, so both planned wave 1. Only one may write it.
    for (const shiftId of Object.keys(SHIFTS)) {
      const writtenBy = [a, b].filter((r) => r.shifts.find((s) => s.shiftId === shiftId)!.written);
      expect(writtenBy).toHaveLength(1);
      expect(await readQuery("shiftEvent", shiftEvents(db, shiftId))).toHaveLength(1);
    }
  });

  it("leaves out a broken substitute document instead of stopping the run", async () => {
    // As if a client had written an invalid weekday in Kari's preferences.
    const kari = (await readDoc("substitute", docRef(db, "substitute", "sub-kari")))!.data;
    // Raw set, past the codec, which would refuse it.
    await docRef(db, "substitute", "sub-kari").set({ ...kari, preferences: { ...kari.preferences, weekdays: [9] } });

    const response = await runMatching(deps, "bjorkelia", admin);
    expect(response.shifts.every((s) => s.written)).toBe(true);
    const decision = await readDoc("decision", docRef(db, "decision", "s-5a_1"));
    expect(decision!.data.candidates).toHaveLength(24);
    expect(decision!.data.candidates.some((c) => c.substituteId === "sub-kari")).toBe(false);
  });

  it("skips shifts that have passed their deadline and returns no run when nothing is open", async () => {
    for (const id of Object.keys(SHIFTS)) {
      await put(db, "shift", id, shift({ status: "offering", deadlineAt: "2026-11-19T04:00:00.000Z", ...SHIFTS[id] }));
    }
    expect(await runMatching(deps, "bjorkelia", admin)).toEqual({ runId: null, shifts: [] });
  });
});
