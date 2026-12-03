import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { handleClaimShift } from "../callables/answers";
import { handleWithdrawAbsence } from "../callables/withdraw_absence";
import { collection, docRef, shiftEvents } from "../data/collections";
import { readDoc, readQuery } from "../data/docs";
import type { Clock } from "../domain/clock";
import { offerId } from "../domain/ids";
import type { Absence } from "../generated/types";
import { staffAuth, substituteAuth } from "../testing/auth";
import { put, seedBjorkelia, testDb } from "../testing/emulator";
import { buildShiftsForAbsence } from "./build_shifts";
import { runMatching } from "./run_matching";

// From absence to shifts and back, on Bjørkelia (step 5). The same handlers
// the trigger and the callables use, against the emulator.
//
// Anne (staff-5a) reports Wednesday evening that she is away all of Thursday
// 19 November. Her Thursday is six lessons in 5A, 08:30 to 14:00.

const t = testDb("absence");
const { db } = t;

let now = "2026-11-18T19:00:00.000Z";
const clock: Clock = { now: () => new Date(now) };
const deps = { db, clock };

const THURSDAY = "abs-anne_2026-11-19_laerer";

function absence(overrides: Partial<Absence> = {}): Absence {
  return {
    tenantId: "fjellvik",
    schoolId: "bjorkelia",
    staffId: "staff-5a",
    startsAt: "2026-11-18T23:00:00.000Z",
    endsAt: "2026-11-19T23:00:00.000Z",
    comment: null,
    substituteNote: null,
    source: "staff",
    status: "active",
    reportedAt: "2026-11-18T19:00:00.000Z",
    reportedBy: "staff-5a",
    ...overrides,
  };
}

async function report(overrides: Partial<Absence> = {}, id = "abs-anne") {
  await put(db, "absence", id, absence(overrides));
  return buildShiftsForAbsence(deps, id);
}

const shiftNow = async (id = THURSDAY) => (await readDoc("shift", docRef(db, "shift", id)))?.data ?? null;

beforeEach(async () => {
  now = "2026-11-18T19:00:00.000Z";
  await t.clear();
  await seedBjorkelia(db);
});
afterAll(() => t.close());

describe("buildShiftsForAbsence", () => {
  it("makes one shift for Anne's Thursday, with her six lessons and a creation event", async () => {
    expect(await report()).toEqual({ result: "shifts", created: [THURSDAY] });

    const shift = await shiftNow();
    expect(shift).toMatchObject({
      absenceId: "abs-anne",
      date: "2026-11-19",
      role: "laerer",
      status: "pending",
      startsAt: "2026-11-19T07:30:00.000Z",
      endsAt: "2026-11-19T13:00:00.000Z",
    });
    expect(shift!.lessons).toHaveLength(6);
    expect(new Set(shift!.lessons.map((l) => l.className))).toEqual(new Set(["5A"]));

    const events = await readQuery("shiftEvent", shiftEvents(db, THURSDAY));
    expect(events.map((e) => e.data)).toMatchObject([{ from: null, to: "pending", actor: "system", cause: "absence_reported" }]);
  });

  it("changes nothing when it runs twice (triggers can)", async () => {
    await report();
    expect(await buildShiftsForAbsence(deps, "abs-anne")).toEqual({ result: "shifts", created: [] });
    expect(await readQuery("shift", collection(db, "shift"))).toHaveLength(1);
    expect(await readQuery("shiftEvent", shiftEvents(db, THURSDAY))).toHaveLength(1);
  });

  it("takes only the afternoon when Anne is away from lunch", async () => {
    await report({ startsAt: "2026-11-19T11:00:00.000Z" });
    const shift = await shiftNow();
    expect(shift!.lessons).toHaveLength(2);
    expect(shift!.startsAt).toBe("2026-11-19T11:30:00.000Z");
  });

  it("builds nothing for an absence that was withdrawn first", async () => {
    expect(await report({ status: "withdrawn" })).toEqual({ result: "nothing", created: [] });
    expect(await readQuery("shift", collection(db, "shift"))).toEqual([]);
  });

  it("makes a task for the admin instead of shifts when the absence is long", async () => {
    expect(await report({ endsAt: "2026-12-10T23:00:00.000Z" })).toEqual({ result: "long_absence", created: [] });
    expect(await readQuery("shift", collection(db, "shift"))).toEqual([]);
    const task = await readDoc("adminTask", docRef(db, "adminTask", "abs-anne_long_absence"));
    expect(task!.data).toMatchObject({ kind: "long_absence", status: "open", absenceId: "abs-anne", schoolId: "bjorkelia" });

    // Twice still gives one task.
    await buildShiftsForAbsence(deps, "abs-anne");
    expect(await readQuery("adminTask", collection(db, "adminTask"))).toHaveLength(1);
  });

  it("feeds matching: runMatchingNow gives offers on Anne's day", async () => {
    await report();
    now = "2026-11-19T05:00:00.000Z";
    const run = await runMatching(deps, "bjorkelia", { actor: "admin", actorId: "staff-rektor" });
    expect(run.shifts).toMatchObject([{ shiftId: THURSDAY, wave: 1, written: true }]);
    expect(run.shifts[0]!.offers).toBeGreaterThan(0);
    expect((await shiftNow())!.status).toBe("offering");
  });
});

describe("withdrawAbsence", () => {
  const withdraw = (auth = staffAuth("staff-5a")) => handleWithdrawAbsence({ absenceId: "abs-anne" }, auth, deps);

  it("withdraws the absence, the open shift and its offers", async () => {
    await report();
    now = "2026-11-19T05:00:00.000Z";
    await runMatching(deps, "bjorkelia", { actor: "admin", actorId: "staff-rektor" });

    now = "2026-11-19T05:10:00.000Z";
    expect(await withdraw()).toEqual({ ok: true });

    expect((await readDoc("absence", docRef(db, "absence", "abs-anne")))!.data.status).toBe("withdrawn");
    expect((await shiftNow())!.status).toBe("withdrawn");
    const offers = await readQuery("offer", collection(db, "offer").where("shiftId", "==", THURSDAY));
    expect(offers.length).toBeGreaterThan(0);
    expect(offers.every((o) => o.data.status === "withdrawn")).toBe(true);

    const events = (await readQuery("shiftEvent", shiftEvents(db, THURSDAY))).map((e) => e.data);
    expect(events.find((e) => e.to === "withdrawn")).toMatchObject({
      from: "offering",
      actor: "staff",
      actorId: "staff-5a",
      cause: "absence_withdrawn",
    });
  });

  it("leaves a shift a substitute has taken, and makes a task for the admin", async () => {
    await report();
    now = "2026-11-19T05:00:00.000Z";
    await runMatching(deps, "bjorkelia", { actor: "admin", actorId: "staff-rektor" });
    const [first] = await readQuery("offer", collection(db, "offer").where("shiftId", "==", THURSDAY));
    await put(db, "offer", first!.id, { ...first!.data, status: "sent", sentAt: now });
    const response = await handleClaimShift(
      { offerId: offerId(THURSDAY, first!.data.substituteId), idempotencyKey: "claim-key-1" },
      substituteAuth(first!.data.substituteId),
      deps,
    );
    expect(response.ok).toBe(true);

    expect(await withdraw()).toEqual({ ok: true });
    expect((await shiftNow())!.status).toBe("claimed");
    const task = await readDoc("adminTask", docRef(db, "adminTask", `${THURSDAY}_withdrawn_with_assignment`));
    expect(task!.data).toMatchObject({ kind: "withdrawn_with_assignment", shiftId: THURSDAY, status: "open" });
  });

  it("lets the admin withdraw for Anne, and is harmless twice", async () => {
    await report();
    expect(await withdraw(staffAuth("staff-rektor", true))).toEqual({ ok: true });
    expect(await withdraw()).toEqual({ ok: true });
    const events = (await readQuery("shiftEvent", shiftEvents(db, THURSDAY))).map((e) => e.data);
    expect(events.filter((e) => e.to === "withdrawn")).toMatchObject([{ actor: "admin", actorId: "staff-rektor" }]);
  });

  it("refuses colleagues and substitutes, and changes nothing", async () => {
    await report();
    await expect(withdraw(staffAuth("staff-6a"))).rejects.toMatchObject({ code: "permission-denied" });
    await expect(withdraw(substituteAuth("sub-kari"))).rejects.toMatchObject({ code: "permission-denied" });
    expect((await shiftNow())!.status).toBe("pending");
  });
});
