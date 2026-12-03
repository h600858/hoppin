import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { handleClaimShift } from "../callables/answers";
import { collection, docRef, shiftEvents } from "../data/collections";
import { readDoc, readQuery } from "../data/docs";
import type { Clock } from "../domain/clock";
import type { Absence } from "../generated/types";
import { substituteAuth } from "../testing/auth";
import { put, seedBjorkelia, testDb } from "../testing/emulator";
import { recordingGateways } from "../testing/gateways";
import { buildShiftsForAbsence } from "./build_shifts";
import { cleanupCallResults, tickSchool } from "./tick";

// A whole morning at Bjørkelia, minute by minute where it matters (step 7).
// The clock is moved by the test, like npm run clock does in the emulator.
//
// Anne (5A) reports Wednesday 21:30 that she is away all of Thursday. Her day
// starts 08:30 (07:30 UTC). Quiet hours are 21:00 to 06:30 (05:30 UTC).

const t = testDb("tick");
const { db } = t;

let now = "";
const clock: Clock = { now: () => new Date(now) };
const deps = { db, clock, gateways: recordingGateways([]), linkBase: "innhopp.no/s/" };

const SHIFT = "abs-anne_2026-11-19_laerer";

async function at(instant: string) {
  now = instant;
  return tickSchool(deps, "bjorkelia");
}

const shiftNow = async () => (await readDoc("shift", docRef(db, "shift", SHIFT)))!.data;
const offers = async () => readQuery("offer", collection(db, "offer").where("shiftId", "==", SHIFT));

async function reportAnne() {
  now = "2026-11-18T20:30:00.000Z";
  const absence: Absence = {
    tenantId: "fjellvik",
    schoolId: "bjorkelia",
    staffId: "staff-5a",
    startsAt: "2026-11-18T23:00:00.000Z",
    endsAt: "2026-11-19T23:00:00.000Z",
    comment: null,
    substituteNote: null,
    source: "staff",
    status: "active",
    reportedAt: now,
    reportedBy: "staff-5a",
  };
  await put(db, "absence", "abs-anne", absence);
  await buildShiftsForAbsence(deps, "abs-anne");
}

beforeEach(async () => {
  await t.clear();
  await seedBjorkelia(db);
  await reportAnne();
});
afterAll(() => t.close());

describe("the tick through a morning", () => {
  it("batches, waits out quiet hours, sends wave 2 and confirms a yes", async () => {
    // 21:31: inside the 90 second batch window.
    expect((await at("2026-11-18T20:31:00.000Z")).firstWave).toEqual([]);
    expect((await shiftNow()).status).toBe("pending");

    // 21:32: wave 1, in quiet hours. The deadline counts from 06:30: normal, 30 minutes.
    expect((await at("2026-11-18T20:32:00.000Z")).firstWave).toEqual([SHIFT]);
    const offering = await shiftNow();
    expect(offering).toMatchObject({ status: "offering", deadlineAt: "2026-11-19T06:00:00.000Z" });
    const firstWave = await offers();
    expect(firstWave.length).toBeGreaterThan(0);
    expect(firstWave.every((o) => o.data.expiresAt === "2026-11-19T06:00:00.000Z")).toBe(true);

    // Midnight and 06:00: quiet, nothing happens.
    expect(await at("2026-11-18T23:00:00.000Z")).toMatchObject({ firstWave: [], nextWave: [], escalate: [] });
    expect(await at("2026-11-19T05:00:00.000Z")).toMatchObject({ firstWave: [], nextWave: [], escalate: [] });

    // 06:33: urgent now (under two hours), every 5 minutes from 06:30. Not
    // yet. Wave 1 goes out now, as the first tick after quiet hours.
    const sending = await at("2026-11-19T05:33:00.000Z");
    expect(sending.nextWave).toEqual([]);
    expect(sending.dispatched.sent.sort()).toEqual(firstWave.map((o) => o.id).sort());

    // 06:35: wave 2, to people not asked before.
    expect((await at("2026-11-19T05:35:00.000Z")).nextWave).toEqual([SHIFT]);
    const all = await offers();
    const secondWave = all.filter((o) => o.data.wave === 2).map((o) => o.data.substituteId);
    expect(secondWave.length).toBeGreaterThan(0);
    expect(secondWave.some((id) => firstWave.some((o) => o.data.substituteId === id))).toBe(false);

    // 06:36: someone from wave 1 says yes.
    const [chosen] = firstWave;
    now = "2026-11-19T05:36:00.000Z";
    const yes = await handleClaimShift(
      { offerId: chosen!.id, idempotencyKey: "morning-yes-1" },
      substituteAuth(chosen!.data.substituteId),
      deps,
    );
    expect(yes.ok).toBe(true);

    // 06:36:30: the undo window is still open.
    expect((await at("2026-11-19T05:36:30.000Z")).confirm).toEqual([]);

    // 06:37: confirmed, with the assignment, and the others closed.
    expect((await at("2026-11-19T05:37:00.000Z")).confirm).toEqual([chosen!.id]);
    expect((await shiftNow()).status).toBe("confirmed");
    expect(await readDoc("assignment", docRef(db, "assignment", chosen!.id))).not.toBeNull();
    const after = await offers();
    expect(after.filter((o) => o.id !== chosen!.id).every((o) => ["withdrawn", "superseded"].includes(o.data.status))).toBe(true);

    // 07:00: nothing to escalate, the shift is taken.
    expect((await at("2026-11-19T06:00:00.000Z")).escalate).toEqual([]);
  });

  it("escalates at the deadline when nobody says yes", async () => {
    await at("2026-11-18T20:32:00.000Z");
    expect((await at("2026-11-19T05:59:00.000Z")).escalate).toEqual([]);

    expect((await at("2026-11-19T06:00:00.000Z")).escalate).toEqual([SHIFT]);
    expect((await shiftNow()).status).toBe("escalated");
    const closed = await offers();
    expect(closed.every((o) => o.data.status === "withdrawn" || o.data.status === "expired")).toBe(true);

    const events = (await readQuery("shiftEvent", shiftEvents(db, SHIFT))).map((e) => e.data);
    expect(events.find((e) => e.to === "escalated")).toMatchObject({ from: "offering", actor: "system", cause: "deadline" });

    // And it stays escalated: no more waves.
    expect(await at("2026-11-19T06:10:00.000Z")).toMatchObject({ nextWave: [], escalate: [] });
  });

  it("does the same thing twice only once", async () => {
    await at("2026-11-18T20:32:00.000Z");
    await at("2026-11-18T20:32:00.000Z");
    const decisions = await readQuery("decision", collection(db, "decision").where("shiftId", "==", SHIFT));
    expect(decisions.map((d) => d.data.wave)).toEqual([1]);
  });
});

describe("cleanupCallResults", () => {
  it("deletes answers older than a day and keeps the rest", async () => {
    const result = (createdAt: string) => ({
      tenantId: "fjellvik",
      callable: "claimShift" as const,
      callerId: "sub-kari",
      offerId: "s1_sub-kari",
      response: { ok: false as const, reason: "allerede_tatt" as const },
      createdAt,
    });
    await put(db, "callResult", "old", result("2026-11-17T05:00:00.000Z"));
    await put(db, "callResult", "new", result("2026-11-18T22:00:00.000Z"));
    now = "2026-11-19T01:00:00.000Z";
    expect(await cleanupCallResults(deps)).toBe(1);
    expect((await readQuery("callResult", collection(db, "callResult"))).map((d) => d.id)).toEqual(["new"]);
  });
});
