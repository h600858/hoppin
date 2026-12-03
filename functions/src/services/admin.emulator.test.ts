import { afterAll, beforeEach, describe, expect, it } from "vitest";
import {
  handleCloseAdminTask,
  handleCreateAbsence,
  handleSetSubstituteStatus,
  handleSubstituteFigures,
  handleUpdateSchoolConfig,
  handleUpsertSubstitute,
} from "../callables/admin";
import { configVersions, docRef } from "../data/collections";
import { readDoc } from "../data/docs";
import type { Clock } from "../domain/clock";
import type {
  AdminTask,
  ConfigSwitches,
  CreateAbsenceRequest,
  SubstituteDetails,
  SubstituteStats,
  UpsertSubstituteRequest,
} from "../generated/types";
import { staffAuth, substituteAuth } from "../testing/auth";
import { put, seedBjorkelia, testDb } from "../testing/emulator";

// The admin web callables (step 11A) on Bjørkelia. Rita Rektorsen
// (staff-rektor) is admin. It is Wednesday 18 November, 20:00 local.

const t = testDb("admin");
const { db } = t;

let now = "2026-11-18T19:00:00.000Z";
const clock: Clock = { now: () => new Date(now) };
const deps = () => ({ db, clock });

const REKTOR = staffAuth("staff-rektor", true);
const EVA = staffAuth("staff-5a");
const NORDLI_ADMIN = staffAuth("staff-nordli", true, ["nordli"]);

const ALL_ON: ConfigSwitches = {
  dispatchEnabled: true,
  roleMatch: true,
  timeCollision: true,
  classBlocks: true,
  workingTimeLimits: true,
  alreadyAsked: true,
};

beforeEach(async () => {
  now = "2026-11-18T19:00:00.000Z";
  await t.clear();
  await seedBjorkelia(db);
});
afterAll(() => t.close());

describe("updateSchoolConfig", () => {
  const update = (settings: Partial<ConfigSwitches>, expectedVersion = 1, auth = REKTOR, reason = "Ferie.") =>
    handleUpdateSchoolConfig(
      { schoolId: "bjorkelia", expectedVersion, settings: { ...ALL_ON, ...settings }, reason },
      auth,
      deps(),
    );

  it("saves the switch and a version in the log", async () => {
    expect(await update({ dispatchEnabled: false })).toEqual({ ok: true, refusal: null, version: 2 });

    const config = await readDoc("schoolConfig", docRef(db, "schoolConfig", "bjorkelia"));
    expect(config!.data.dispatchEnabled).toBe(false);
    expect(config!.data.version).toBe(2);
    expect(config!.data.updatedBy).toBe("staff-rektor");

    const version = await readDoc("configVersion", configVersions(db, "bjorkelia").doc("2"));
    expect(version!.data).toMatchObject({
      version: 2,
      changedAt: now,
      changedBy: "staff-rektor",
      reason: "Ferie.",
      changes: [{ setting: "dispatchEnabled", from: true, to: false }],
    });
    expect(version!.data.config).toEqual(config!.data);
  });

  it("refuses when someone else saved first", async () => {
    await update({ alreadyAsked: false });
    expect(await update({ classBlocks: false })).toEqual({ ok: false, refusal: "stale_version", version: null });
  });

  it("refuses without a reason, and without a change", async () => {
    expect(await update({ alreadyAsked: false }, 1, REKTOR, " ")).toMatchObject({ refusal: "reason_missing" });
    expect(await update({})).toMatchObject({ refusal: "no_change" });
    const config = await readDoc("schoolConfig", docRef(db, "schoolConfig", "bjorkelia"));
    expect(config!.data.version).toBe(1);
  });

  it("only for admin at the school", async () => {
    await expect(update({ dispatchEnabled: false }, 1, EVA)).rejects.toThrow(/administrator/);
    await expect(update({ dispatchEnabled: false }, 1, NORDLI_ADMIN)).rejects.toThrow(/administrator/);
  });

  it("cannot be asked to touch the police certificate", async () => {
    await expect(
      handleUpdateSchoolConfig(
        { schoolId: "bjorkelia", expectedVersion: 1, settings: { ...ALL_ON, policeCertificate: false }, reason: "x" },
        REKTOR,
        deps(),
      ),
    ).rejects.toThrow(/Ugyldig/);
  });
});

describe("createAbsence", () => {
  const request = (overrides: Partial<CreateAbsenceRequest> = {}): CreateAbsenceRequest => ({
    staffId: "staff-5a",
    date: "2026-11-19",
    lastDate: null,
    from: null,
    to: null,
    substituteNote: null,
    comment: "Kurs i Bergen",
    idempotencyKey: "rektor-key-0001",
    ...overrides,
  });

  it("reports for Eva, with the comment for the school, and builds her Thursday", async () => {
    const answer = await handleCreateAbsence(request(), REKTOR, deps());
    expect(answer.ok).toBe(true);
    expect(answer.shiftIds).toHaveLength(1);
    const absence = await readDoc("absence", docRef(db, "absence", answer.absenceId!));
    expect(absence!.data).toMatchObject({
      staffId: "staff-5a",
      source: "admin",
      reportedBy: "staff-rektor",
      comment: "Kurs i Bergen",
    });
  });

  it("the same key twice gives one absence", async () => {
    const first = await handleCreateAbsence(request(), REKTOR, deps());
    const second = await handleCreateAbsence(request(), REKTOR, deps());
    expect(second.absenceId).toBe(first.absenceId);
  });

  it("refuses a note that names her", async () => {
    const answer = await handleCreateAbsence(request({ substituteNote: "Eva Fjeld er borte." }), REKTOR, deps());
    expect(answer).toMatchObject({ ok: false, refusal: "note_sensitive" });
  });

  it("only for admin at her school, and never for staff who are not admin", async () => {
    await expect(handleCreateAbsence(request(), EVA, deps())).rejects.toThrow(/administrator/);
    await expect(handleCreateAbsence(request(), NORDLI_ADMIN, deps())).rejects.toThrow(/administrator/);
    await expect(handleCreateAbsence(request({ staffId: "staff-unknown" }), REKTOR, deps())).rejects.toThrow(
      /administrator/,
    );
  });
});

describe("the register", () => {
  const details: SubstituteDetails = {
    name: "Sofie Berg",
    phone: "+4700000130",
    email: null,
    roles: ["assistent", "sfo"],
    qualifications: {
      teacherEducation: false,
      certificates: [],
      teachingSubjects: [],
      policeCertificate: { issuedOn: "2025-08-30", expiresOn: "2028-08-30" },
    },
    classBlocks: [],
  };
  const upsert = (overrides: Partial<UpsertSubstituteRequest> = {}, auth = REKTOR) =>
    handleUpsertSubstitute(
      { schoolId: "bjorkelia", substituteId: null, idempotencyKey: "rektor-key-0002", details, ...overrides },
      auth,
      deps(),
    );

  it("adds a substitute: active, at the school, with default preferences and no login", async () => {
    const answer = await upsert();
    expect(answer.ok).toBe(true);
    const sofie = await readDoc("substitute", docRef(db, "substitute", answer.substituteId!));
    expect(sofie!.data).toMatchObject({
      tenantId: "fjellvik",
      schoolIds: ["bjorkelia"],
      name: "Sofie Berg",
      status: "active",
      authUid: null,
    });
    expect(sofie!.data.preferences.weekdays).toEqual([1, 2, 3, 4, 5]);
    // The same key again adds her once.
    expect(await upsert()).toEqual(answer);
  });

  it("changes a substitute and keeps what is hers", async () => {
    const before = await readDoc("substitute", docRef(db, "substitute", "sub-kari"));
    const answer = await upsert({
      substituteId: "sub-kari",
      details: { ...details, name: "Kari Nes", phone: "+4700000101", roles: ["laerer"] },
    });
    expect(answer).toEqual({ ok: true, refusal: null, substituteId: "sub-kari" });
    const after = await readDoc("substitute", docRef(db, "substitute", "sub-kari"));
    expect(after!.data.roles).toEqual(["laerer"]);
    expect(after!.data.preferences).toEqual(before!.data.preferences);
    expect(after!.data.status).toBe(before!.data.status);
  });

  it("refuses a number someone else has, and certificate dates the wrong way", async () => {
    expect(await upsert({ details: { ...details, phone: "+4700000102" } })).toMatchObject({ refusal: "phone_taken" });
    expect(await upsert({ details: { ...details, phone: "+4700000007" } })).toMatchObject({ refusal: "phone_taken" });
    // Randi has left: her old number is free.
    expect(await upsert({ details: { ...details, phone: "+4700000115" } })).toMatchObject({ ok: true });
    const backwards = { issuedOn: "2028-08-30", expiresOn: "2025-08-30" };
    expect(
      await upsert({
        idempotencyKey: "rektor-key-0003",
        details: { ...details, qualifications: { ...details.qualifications, policeCertificate: backwards } },
      }),
    ).toMatchObject({ refusal: "certificate_dates" });
  });

  it("only for admin at the school", async () => {
    await expect(upsert({}, EVA)).rejects.toThrow(/administrator/);
    await expect(upsert({ schoolId: "nordli" }, NORDLI_ADMIN)).resolves.toMatchObject({ ok: true });
    await expect(
      upsert({ schoolId: "nordli", substituteId: "sub-kari", idempotencyKey: "nordli-key-01" }, NORDLI_ADMIN),
    ).rejects.toThrow(/administrator/);
  });

  it("pauses and activates, but never brings back someone who has left", async () => {
    const pause = (substituteId: string, status: "active" | "paused", auth = REKTOR) =>
      handleSetSubstituteStatus({ substituteId, status }, auth, deps());
    expect(await pause("sub-kari", "paused")).toEqual({ changed: true });
    expect(await pause("sub-kari", "paused")).toEqual({ changed: false });
    expect((await readDoc("substitute", docRef(db, "substitute", "sub-kari")))!.data.status).toBe("paused");
    expect(await pause("sub-kari", "active")).toEqual({ changed: true });
    await expect(pause("sub-randi", "active")).rejects.toThrow(/sluttet/);
    await expect(pause("sub-kari", "paused", NORDLI_ADMIN)).rejects.toThrow(/administrator/);
    await expect(pause("sub-nobody", "paused")).rejects.toThrow(/administrator/);
  });

  it("figures: assignments the last 30 days and the yes rate, nothing more", async () => {
    const stats = (offersTotal: number, offersAccepted: number, assignmentsLast30Days: number): SubstituteStats => ({
      tenantId: "fjellvik",
      substituteId: "sub-kari",
      computedAt: now,
      offersTotal,
      offersAccepted,
      offeredByWeekday: [0, 0, 0, 0, 0, 0, 0],
      acceptedByWeekday: [0, 0, 0, 0, 0, 0, 0],
      assignmentsTotal: assignmentsLast30Days,
      assignmentsLast30Days,
      attendanceRate: null,
      lateCancellationRate: 0,
      schoolRating: null,
      classVisits: [],
      lastOfferedAt: null,
    });
    await put(db, "substituteStats", "sub-kari", stats(11, 9, 7));
    await put(db, "substituteStats", "sub-per", { ...stats(3, 3, 1), substituteId: "sub-per" });

    const { figures } = await handleSubstituteFigures({ schoolId: "bjorkelia" }, REKTOR, deps());
    expect(figures).toHaveLength(25);
    expect(figures.find((f) => f.substituteId === "sub-kari")).toEqual({
      substituteId: "sub-kari",
      assignmentsLast30Days: 7,
      acceptRate: 0.82,
    });
    // Fewer than five offers: «Ny».
    expect(figures.find((f) => f.substituteId === "sub-per")!.acceptRate).toBeNull();
    expect(figures.find((f) => f.substituteId === "sub-ola")).toEqual({
      substituteId: "sub-ola",
      assignmentsLast30Days: 0,
      acceptRate: null,
    });
    await expect(handleSubstituteFigures({ schoolId: "bjorkelia" }, substituteAuth("sub-kari"), deps())).rejects.toThrow(
      /administrator/,
    );
  });
});

describe("closeAdminTask", () => {
  const task = (overrides: Partial<AdminTask> = {}): AdminTask => ({
    tenantId: "fjellvik",
    schoolId: "bjorkelia",
    kind: "long_absence",
    status: "open",
    absenceId: "abs-003",
    shiftId: null,
    staffId: null,
    substituteId: null,
    escalationId: null,
    createdAt: "2026-11-18T18:00:00.000Z",
    resolvedAt: null,
    resolvedBy: null,
    ...overrides,
  });

  it("closes a task once, with who and when", async () => {
    await put(db, "adminTask", "abs-003_long_absence", task());
    expect(await handleCloseAdminTask({ taskId: "abs-003_long_absence" }, REKTOR, deps())).toEqual({ closed: true });
    expect(await handleCloseAdminTask({ taskId: "abs-003_long_absence" }, REKTOR, deps())).toEqual({ closed: false });
    const closed = await readDoc("adminTask", docRef(db, "adminTask", "abs-003_long_absence"));
    expect(closed!.data).toMatchObject({ status: "done", resolvedAt: now, resolvedBy: "staff-rektor" });
  });

  it("leaves escalations to their own actions", async () => {
    await put(db, "adminTask", "esc-1_escalation", task({ kind: "escalation", escalationId: "esc-1", absenceId: null }));
    expect(await handleCloseAdminTask({ taskId: "esc-1_escalation" }, REKTOR, deps())).toEqual({ closed: false });
  });

  it("only for admin at the school", async () => {
    await put(db, "adminTask", "abs-003_long_absence", task());
    await expect(handleCloseAdminTask({ taskId: "abs-003_long_absence" }, NORDLI_ADMIN, deps())).rejects.toThrow(
      /administrator/,
    );
    await expect(handleCloseAdminTask({ taskId: "nothing" }, REKTOR, deps())).rejects.toThrow(/administrator/);
  });
});
