import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { handleClaimShift } from "../callables/answers";
import { handleRegisterPushToken } from "../callables/register_push_token";
import {
  handleMarkOfferOpened,
  handleMyData,
  handleRemoveUnavailable,
  handleSetUnavailable,
  handleUpdatePreferences,
} from "../callables/substitute_self";
import { collection, docRef } from "../data/collections";
import { type Doc, readDoc, readQuery } from "../data/docs";
import type { Clock } from "../domain/clock";
import type { Absence, Offer, Substitute } from "../generated/types";
import { staffAuth, substituteAuth } from "../testing/auth";
import { put, seedBjorkelia, testDb } from "../testing/emulator";
import { recordingGateways } from "../testing/gateways";
import { buildShiftsForAbsence } from "./build_shifts";
import { messageId } from "./dispatch";
import { tickSchool } from "./tick";
import { unavailableId } from "./substitute_self";

// Step 9A: what the substitute does for herself. Eva Fjeld (5A) is away
// Thursday 19 November, wave 1 goes out at 06:30 (05:30 UTC), as in 8A.

const t = testDb("substitute-self");
const { db } = t;
let now = "";
const clock: Clock = { now: () => new Date(now) };
const gateways = recordingGateways([]);
const deps = () => ({ db, clock, gateways, linkBase: "innhopp.no/s/" });

const SHIFT = "abs-eva_2026-11-19_laerer";
/** Thursday 19 November, the whole local day. */
const THURSDAY = { startsAt: "2026-11-18T23:00:00.000Z", endsAt: "2026-11-19T23:00:00.000Z" };

let asked: Doc<Offer>;
let kari: string;
const auth = () => substituteAuth(kari);

async function substitute(): Promise<Substitute> {
  return (await readDoc("substitute", docRef(db, "substitute", kari)))!.data;
}

beforeEach(async () => {
  await t.clear();
  await seedBjorkelia(db);
  now = "2026-11-18T20:30:00.000Z";
  const absence: Absence = {
    tenantId: "fjellvik",
    schoolId: "bjorkelia",
    staffId: "staff-5a",
    startsAt: THURSDAY.startsAt,
    endsAt: THURSDAY.endsAt,
    comment: null,
    substituteNote: null,
    source: "staff",
    status: "active",
    reportedAt: now,
    reportedBy: "staff-5a",
  };
  await put(db, "absence", "abs-eva", absence);
  await buildShiftsForAbsence(deps(), "abs-eva");
  now = "2026-11-18T20:32:00.000Z";
  await tickSchool(deps(), "bjorkelia");
  asked = (await readQuery("offer", collection(db, "offer").where("shiftId", "==", SHIFT)))[0]!;
  kari = asked.data.substituteId;
});
afterAll(() => t.close());

describe("markOfferOpened", () => {
  it("marks the push as opened, so no SMS follows", async () => {
    await handleRegisterDevice();
    now = "2026-11-19T05:30:00.000Z";
    await tickSchool(deps(), "bjorkelia");
    now = "2026-11-19T05:30:40.000Z";
    expect(await handleMarkOfferOpened({ offerId: asked.id }, auth(), deps())).toEqual({ ok: true });
    const push = await readDoc("message", docRef(db, "message", messageId(asked.id, "offer", "push")));
    expect(push!.data.openedAt).toBe(now);

    now = "2026-11-19T05:33:00.000Z";
    expect((await tickSchool(deps(), "bjorkelia")).dispatched.fallback).toEqual([]);
  });

  it("does nothing for someone else's offer, without saying so", async () => {
    expect(await handleMarkOfferOpened({ offerId: asked.id }, substituteAuth("sub-other"), deps())).toEqual({ ok: true });
  });

  it("is for substitutes only", async () => {
    await expect(handleMarkOfferOpened({ offerId: asked.id }, staffAuth("staff-rektor", true), deps())).rejects.toThrow(/vikar/i);
  });
});

async function handleRegisterDevice() {
  await handleRegisterPushToken({ idType: "token", token: `tok-${kari}`, platform: "android" }, auth(), deps());
}

describe("updatePreferences", () => {
  it("changes when she wants to work, and nothing else", async () => {
    const before = await substitute();
    const preferences = { ...before.preferences, weekdays: [4, 1, 2] as (1 | 2 | 4)[], maxDaysPerWeek: 3 };
    expect(await handleUpdatePreferences({ preferences }, auth(), deps())).toEqual({ ok: true, refusal: null });
    const after = await substitute();
    expect(after.preferences).toEqual({ ...preferences, weekdays: [1, 2, 4] });
    expect(after.qualifications).toEqual(before.qualifications);
  });

  it("refuses a day that ends before it starts, and no weekdays", async () => {
    const { preferences } = await substitute();
    expect(
      await handleUpdatePreferences({ preferences: { ...preferences, earliestStart: "15:00", latestEnd: "08:00" } }, auth(), deps()),
    ).toEqual({ ok: false, refusal: "earliest_after_latest" });
    expect(await handleUpdatePreferences({ preferences: { ...preferences, weekdays: [] } }, auth(), deps())).toEqual({
      ok: false,
      refusal: "no_weekdays",
    });
    expect((await substitute()).preferences).toEqual(preferences);
  });

  it("refuses anything but the preferences", async () => {
    const { preferences, qualifications } = await substitute();
    await expect(handleUpdatePreferences({ preferences, qualifications }, auth(), deps())).rejects.toThrow();
  });
});

describe("setUnavailable", () => {
  it("stores the period and withdraws a queued offer in it", async () => {
    now = "2026-11-18T21:00:00.000Z";
    const response = await handleSetUnavailable(THURSDAY, auth(), deps());
    expect(response).toEqual({
      ok: true,
      refusal: null,
      availabilityId: unavailableId(kari, THURSDAY.startsAt, THURSDAY.endsAt),
      declinedOfferIds: [],
      conflictingShiftIds: [],
    });
    expect((await readDoc("offer", docRef(db, "offer", asked.id)))!.data.status).toBe("withdrawn");
    const period = await readDoc("availability", docRef(db, "availability", response.availabilityId!));
    expect(period!.data).toMatchObject({ kind: "unavailable", source: "substitute", ...THURSDAY });
  });

  it("declines a sent offer in the period, so the next wave can go on", async () => {
    now = "2026-11-19T05:30:00.000Z";
    await tickSchool(deps(), "bjorkelia");
    now = "2026-11-19T05:31:00.000Z";
    const response = await handleSetUnavailable(THURSDAY, auth(), deps());
    expect(response.declinedOfferIds).toEqual([asked.id]);
    expect((await readDoc("offer", docRef(db, "offer", asked.id)))!.data.status).toBe("declined");
  });

  it("leaves a shift she has, and says so", async () => {
    now = "2026-11-19T05:30:00.000Z";
    await tickSchool(deps(), "bjorkelia");
    now = "2026-11-19T05:31:00.000Z";
    await handleClaimShift({ offerId: asked.id, idempotencyKey: "self-test-01" }, auth(), deps());
    now = "2026-11-19T05:31:20.000Z";
    const response = await handleSetUnavailable(THURSDAY, auth(), deps());
    expect(response.conflictingShiftIds).toEqual([SHIFT]);
    expect((await readDoc("shift", docRef(db, "shift", SHIFT)))!.data.status).toBe("claimed");
  });

  it("refuses an impossible period", async () => {
    now = "2026-11-18T21:00:00.000Z";
    expect((await handleSetUnavailable({ startsAt: THURSDAY.endsAt, endsAt: THURSDAY.startsAt }, auth(), deps())).refusal).toBe(
      "ends_before_start",
    );
    expect(await readQuery("availability", collection(db, "availability").where("substituteId", "==", kari))).toEqual([]);
  });

  it("is the same period when sent twice", async () => {
    now = "2026-11-18T21:00:00.000Z";
    await handleSetUnavailable(THURSDAY, auth(), deps());
    await handleSetUnavailable(THURSDAY, auth(), deps());
    expect(await readQuery("availability", collection(db, "availability").where("substituteId", "==", kari))).toHaveLength(1);
  });
});

describe("removeUnavailable", () => {
  it("removes her own period, but not one the school set", async () => {
    now = "2026-11-18T21:00:00.000Z";
    const { availabilityId } = await handleSetUnavailable(THURSDAY, auth(), deps());
    await put(db, "availability", "by-school", {
      tenantId: "fjellvik",
      substituteId: kari,
      kind: "unavailable",
      startsAt: THURSDAY.startsAt,
      endsAt: THURSDAY.endsAt,
      source: "admin",
      createdAt: now,
    });
    expect(await handleRemoveUnavailable({ availabilityId: "by-school" }, auth(), deps())).toEqual({ removed: false });
    expect(await handleRemoveUnavailable({ availabilityId: availabilityId! }, substituteAuth("sub-other"), deps())).toEqual({
      removed: false,
    });
    expect(await handleRemoveUnavailable({ availabilityId: availabilityId! }, auth(), deps())).toEqual({ removed: true });
    expect(await readDoc("availability", docRef(db, "availability", availabilityId!))).toBeNull();
  });
});

describe("myData", () => {
  it("shows her profile, offers, messages, and why she was not asked", async () => {
    now = "2026-11-19T05:30:00.000Z";
    await tickSchool(deps(), "bjorkelia");
    now = "2026-11-19T06:10:00.000Z";
    const data = await handleMyData({}, auth(), deps());

    expect(data.profile.name).toBe((await substitute()).name);
    expect(data.offers.map((o) => o.offerId)).toContain(asked.id);
    expect(data.offers.find((o) => o.offerId === asked.id)!.shift).toEqual({
      shiftId: SHIFT,
      schoolName: "Bjørkelia skole",
      role: "laerer",
      startsAt: expect.any(String) as string,
      endsAt: expect.any(String) as string,
      classNames: ["5A"],
      subjects: expect.any(Array) as string[],
    });
    expect(data.messages.length).toBeGreaterThan(0);
    // Never who is away (rule 11).
    expect(JSON.stringify(data)).not.toContain("Eva");
  });

  it("explains why someone who was considered was not asked", async () => {
    const decision = (await readQuery("decision", collection(db, "decision").where("shiftId", "==", SHIFT)))[0]!;
    const notPicked = decision.data.candidates.find((c) => !c.selected)!.substituteId;
    now = "2026-11-19T06:10:00.000Z";
    const data = await handleMyData({}, substituteAuth(notPicked), deps());
    expect(data.notAsked).toHaveLength(1);
    expect(data.notAsked[0]!.shift.shiftId).toBe(SHIFT);
    expect(data.notAsked[0]!.why.length).toBeGreaterThan(0);
    expect(JSON.stringify(data.notAsked)).not.toContain(kari);
  });

  it("is only her own", async () => {
    await expect(handleMyData({ substituteId: "sub-per" }, auth(), deps())).rejects.toThrow();
  });
});
