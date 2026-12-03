import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { handleReportAbsence } from "../callables/absence_report";
import { collection, docRef } from "../data/collections";
import { readDoc, readQuery } from "../data/docs";
import type { Clock } from "../domain/clock";
import type { ReportAbsenceRequest, Shift } from "../generated/types";
import { staffAuth, substituteAuth } from "../testing/auth";
import { put, seedBjorkelia, testDb } from "../testing/emulator";
import { type RecordingGateways, recordingGateways } from "../testing/gateways";
import { notifyCovered } from "./dispatch";
import { registerPushToken } from "./push_tokens";

// reportAbsence and the covered push (step 10A), on Bjørkelia. Eva Fjeld
// (staff-5a) reports Wednesday 18 November that she is away all of Thursday.
// Her Thursday is six lessons in 5A, 08:30 to 14:00. Quiet hours are 21:00
// to 06:30.

const t = testDb("absence-report");
const { db } = t;

let now = "2026-11-18T19:00:00.000Z"; // 20:00 local, before quiet hours
const clock: Clock = { now: () => new Date(now) };
let gateways: RecordingGateways;
const deps = () => ({ db, clock, gateways, linkBase: "innhopp.no/s/" });

const EVA = staffAuth("staff-5a");

function request(overrides: Partial<ReportAbsenceRequest> = {}): ReportAbsenceRequest {
  return {
    date: "2026-11-19",
    lastDate: null,
    from: null,
    to: null,
    substituteNote: "Prøve i matte. Opplegget ligger på pulten.",
    idempotencyKey: "eva-key-0001",
    ...overrides,
  };
}

const report = (overrides: Partial<ReportAbsenceRequest> = {}, auth = EVA) =>
  handleReportAbsence(request(overrides), auth, deps());

beforeEach(async () => {
  now = "2026-11-18T19:00:00.000Z";
  gateways = recordingGateways([]);
  await t.clear();
  await seedBjorkelia(db);
});
afterAll(() => t.close());

describe("reportAbsence", () => {
  it("writes the absence, builds Thursday at once and answers with the receipt", async () => {
    const answer = await report();
    expect(answer.ok).toBe(true);
    expect(answer.refusal).toBeNull();
    const absenceId = answer.absenceId!;
    expect(answer.shiftIds).toEqual([`${absenceId}_2026-11-19_laerer`]);
    // 20:00 is before quiet hours: the first requests may go out now.
    expect(answer.firstDispatchAt).toBe(now);

    const absence = await readDoc("absence", docRef(db, "absence", absenceId));
    expect(absence!.data).toEqual({
      tenantId: "fjellvik",
      schoolId: "bjorkelia",
      staffId: "staff-5a",
      startsAt: "2026-11-18T23:00:00.000Z",
      endsAt: "2026-11-19T23:00:00.000Z",
      comment: null,
      substituteNote: "Prøve i matte. Opplegget ligger på pulten.",
      source: "staff",
      status: "active",
      reportedAt: now,
      reportedBy: "staff-5a",
    });
    const shift = await readDoc("shift", docRef(db, "shift", answer.shiftIds[0]!));
    expect(shift!.data.lessons).toHaveLength(6);
    // The note follows the shift, for the substitute's app.
    expect(shift!.data.substituteNote).toBe("Prøve i matte. Opplegget ligger på pulten.");
  });

  it("in quiet hours, the first requests wait until 06:30", async () => {
    now = "2026-11-18T20:10:00.000Z"; // 21:10 local
    const answer = await report();
    expect(answer.firstDispatchAt).toBe("2026-11-19T05:30:00.000Z");
  });

  it("the same key twice gives the same answer, and one absence", async () => {
    const first = await report();
    now = "2026-11-18T19:01:00.000Z";
    const second = await report();
    expect(second.absenceId).toBe(first.absenceId);
    expect(second.shiftIds).toEqual(first.shiftIds);
    expect(await readQuery("absence", collection(db, "absence"))).toHaveLength(1);
    expect(await readQuery("shift", collection(db, "shift"))).toHaveLength(1);
  });

  it("the same key for another absence is refused", async () => {
    await report();
    await expect(report({ date: "2026-11-20" })).rejects.toThrow(/nøkkelen/);
  });

  it("part of the day: from 12:00 covers only the afternoon", async () => {
    const answer = await report({ from: "12:00" });
    const shift = await readDoc("shift", docRef(db, "shift", answer.shiftIds[0]!));
    expect(shift!.data.lessons).toHaveLength(2);
  });

  it("a blank note is no note", async () => {
    const answer = await report({ substituteNote: "   " });
    const absence = await readDoc("absence", docRef(db, "absence", answer.absenceId!));
    expect(absence!.data.substituteNote).toBeNull();
  });

  it("refuses a period that is too long, and writes nothing", async () => {
    const answer = await report({ lastDate: "2026-12-10" });
    expect(answer).toEqual({ ok: false, refusal: "too_long", absenceId: null, shiftIds: [], firstDispatchAt: null });
    expect(await readQuery("absence", collection(db, "absence"))).toEqual([]);
  });

  it("refuses a note that says why, or names her (rule 11), and writes nothing", async () => {
    expect((await report({ substituteNote: "Er hos legen, tilbake fredag." })).refusal).toBe("note_sensitive");
    expect((await report({ substituteNote: "Hilsen Eva Fjeld" })).refusal).toBe("note_sensitive");
    expect(await readQuery("absence", collection(db, "absence"))).toEqual([]);
  });

  it("is for staff only, and only for active staff", async () => {
    await expect(report({}, substituteAuth("sub-kari"))).rejects.toThrow(/ansatte/);
    await expect(report({}, staffAuth("staff-nobody"))).rejects.toThrow(/aktiv ansatt/);
  });
});

describe("the covered push", () => {
  async function evaHasTheApp() {
    await registerPushToken(
      { db, clock },
      { tenantId: "fjellvik", personKind: "staff", personId: "staff-5a", authUid: "uid-staff-5a" },
      { idType: "fid", token: "fid-eva-1", platform: "android" },
    );
  }

  /** Moves the shift to a status, as the tick or an admin would, and runs the trigger. */
  async function move(shiftId: string, status: Shift["status"]) {
    const before = (await readDoc("shift", docRef(db, "shift", shiftId)))!.data;
    const after: Shift = { ...before, status };
    await put(db, "shift", shiftId, after);
    return notifyCovered(deps(), shiftId, before, after);
  }

  it("tells Eva once, when her day is covered", async () => {
    await evaHasTheApp();
    const answer = await report();
    const shiftId = answer.shiftIds[0]!;
    now = "2026-11-19T05:40:00.000Z";

    // A yes can still be undone: not yet.
    expect(await move(shiftId, "claimed")).toBe(false);
    expect(await move(shiftId, "confirmed")).toBe(true);
    expect(gateways.push_sent).toHaveLength(1);
    expect(gateways.push_sent[0]).toMatchObject({
      title: "Timene dine er dekket",
      body: "Alle timene dine tor 19.11 har vikar.",
    });
    const message = await readDoc("message", docRef(db, "message", `${answer.absenceId}_covered_push`));
    expect(message!.data).toMatchObject({ kind: "covered", recipientKind: "staff", recipientId: "staff-5a" });

    // Once: the trigger running again sends nothing.
    expect(await move(shiftId, "completed")).toBe(false);
    expect(gateways.push_sent).toHaveLength(1);
  });

  it("nothing without the app, or in quiet hours", async () => {
    const answer = await report();
    const shiftId = answer.shiftIds[0]!;
    now = "2026-11-19T05:40:00.000Z";
    expect(await move(shiftId, "confirmed")).toBe(false);

    await evaHasTheApp();
    await move(shiftId, "offering");
    now = "2026-11-19T04:00:00.000Z"; // 05:00 local, quiet
    expect(await move(shiftId, "manually_assigned")).toBe(false);
    expect(gateways.push_sent).toEqual([]);
  });
});
