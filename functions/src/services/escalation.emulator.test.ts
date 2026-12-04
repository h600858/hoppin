import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { handleAssignManually, handleResolveEscalation, handleSendNewWave } from "../callables/escalation";
import { handleRegisterPushToken } from "../callables/register_push_token";
import { handleWithdrawAbsence } from "../callables/withdraw_absence";
import { collection, docRef } from "../data/collections";
import { type Doc, readDoc, readQuery } from "../data/docs";
import type { Clock } from "../domain/clock";
import type { Absence, Escalation, SchoolConfig } from "../generated/types";
import { staffAuth, substituteAuth } from "../testing/auth";
import { put, seedBjorkelia, testDb } from "../testing/emulator";
import { type RecordingGateways, recordingGateways } from "../testing/gateways";
import { claimShift, declineOffer } from "./answers";
import { buildShiftsForAbsence } from "./build_shifts";
import { messageId } from "./dispatch";
import { tickSchool } from "./tick";

// Step 8B through a morning at Bjørkelia where nobody says yes. Eva Fjeld
// (5A) reports Wednesday evening that she is away Thursday. The offers go out
// at 06:30, one substitute says no, the rest never answer, and the deadline
// passes at 07:00 (06:00 UTC). Rektor has the app, the inspector does not.

const t = testDb("escalation");
const { db } = t;

let now = "";
const clock: Clock = { now: () => new Date(now) };
let gateways: RecordingGateways;
const deps = () => ({ db, clock, gateways, linkBase: "innhopp.no/s/" });

const SHIFT = "abs-eva_2026-11-19_laerer";
const REKTOR = staffAuth("staff-rektor", true);

async function at(instant: string) {
  now = instant;
  return tickSchool(deps(), "bjorkelia");
}

const shift = async () => (await readDoc("shift", docRef(db, "shift", SHIFT)))!.data;
const escalations = async () => readQuery("escalation", collection(db, "escalation").where("shiftId", "==", SHIFT));
const offers = async () => readQuery("offer", collection(db, "offer").where("shiftId", "==", SHIFT));

async function setConfig(change: Partial<SchoolConfig>) {
  const config = (await readDoc("schoolConfig", docRef(db, "schoolConfig", "bjorkelia")))!;
  await put(db, "schoolConfig", "bjorkelia", { ...config.data, ...change });
}

let decliner = "";

/** Up to the deadline: offers at 06:30, one no, then 07:00 escalates. */
async function untilEscalated(): Promise<Doc<Escalation>> {
  await at("2026-11-19T05:30:00.000Z");
  const [first] = (await offers()).filter((o) => o.data.status === "sent");
  decliner = first!.data.substituteId;
  now = "2026-11-19T05:33:00.000Z";
  await declineOffer(deps(), { tenantId: "fjellvik", substituteId: decliner }, { offerId: first!.id, reason: "kan_ikke" });
  const summary = await at("2026-11-19T06:00:00.000Z");
  expect(summary.escalate).toEqual([SHIFT]);
  const [escalation] = await escalations();
  return escalation!;
}

beforeEach(async () => {
  await t.clear();
  await seedBjorkelia(db);
  gateways = recordingGateways([]);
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
  await put(db, "absence", "abs-eva", absence);
  await buildShiftsForAbsence(deps(), "abs-eva");
  await at("2026-11-18T20:32:00.000Z");
  await handleRegisterPushToken({ idType: "fid", token: "fid-rektor", platform: "ios" }, REKTOR, deps());
});
afterAll(() => t.close());

describe("the decision package at the deadline", () => {
  it("escalates with who was asked, what they answered, and five suggestions", async () => {
    const escalation = await untilEscalated();
    const decisions = await readQuery("decision", collection(db, "decision").where("shiftId", "==", SHIFT));
    const lastWave = Math.max(...decisions.map((d) => d.data.wave));
    expect(escalation.id).toBe(`${SHIFT}_${lastWave}`);
    expect((await shift()).status).toBe("escalated");

    const sent = (await offers()).filter((o) => o.data.sentAt !== null);
    expect(escalation.data.asked).toHaveLength(sent.length);
    expect(escalation.data.asked.find((a) => a.substituteId === decliner)).toMatchObject({
      answer: "declined",
      respondedAt: "2026-11-19T05:33:00.000Z",
    });
    expect(escalation.data.asked.filter((a) => a.answer === "no_answer")).toHaveLength(sent.length - 1);

    const askedIds = new Set((await offers()).map((o) => o.data.substituteId));
    expect(escalation.data.suggestions.length).toBeGreaterThan(0);
    expect(escalation.data.suggestions.length).toBeLessThanOrEqual(5);
    escalation.data.suggestions.forEach((s, i) => {
      expect(s.rank).toBe(i + 1);
      expect(askedIds.has(s.substituteId)).toBe(false);
      expect(s.reason.length).toBeGreaterThan(0);
    });
    expect(escalation.data.notifiedStaffIds).toEqual(["staff-rektor", "staff-inspektor"]);
  });

  it("lists staff who are free, never the one who is away", async () => {
    const escalation = await untilEscalated();
    expect(escalation.data.alternatives.length).toBeGreaterThan(0);
    for (const alternative of escalation.data.alternatives) {
      expect(alternative.staffId).not.toBe("staff-5a");
      expect(alternative.freeLessons).toBeGreaterThan(0);
    }
  });

  it("puts a task in the admin inbox that points to the package", async () => {
    const escalation = await untilEscalated();
    const task = await readDoc("adminTask", docRef(db, "adminTask", `${escalation.id}_escalation`));
    expect(task!.data).toMatchObject({ kind: "escalation", status: "open", shiftId: SHIFT, escalationId: escalation.id });
  });

  it("never names the absent person (rule 11)", async () => {
    const escalation = await untilEscalated();
    const text = JSON.stringify(escalation.data) + JSON.stringify((await readQuery("message", collection(db, "message"))).map((m) => m.data.body));
    expect(text).not.toContain("Eva");
    expect(text).not.toContain("Fjeld");
  });
});

describe("alerting the admins", () => {
  const alert = async (staffId: string, channel: "push" | "sms") =>
    (await readDoc("message", docRef(db, "message", messageId(`${(await escalations())[0]!.id}_${staffId}`, "escalation", channel))))?.data ?? null;

  it("sends push to rektor and SMS to the inspector at once, then SMS to rektor after two minutes", async () => {
    await untilEscalated();
    expect(await alert("staff-rektor", "push")).toMatchObject({ kind: "escalation", recipientKind: "staff", status: "logged" });
    expect((await alert("staff-rektor", "push"))!.title).toBe("Ingen vikar ennå: 5A tor 19.11");
    expect((await alert("staff-inspektor", "sms"))!.body).toMatch(/^Innhopp: ingen vikar ennå for 5A tor 19\.11 kl 08:30-14:00\. \d+ spurt, ingen ja\./);
    expect(await alert("staff-rektor", "sms")).toBeNull();

    expect((await at("2026-11-19T06:01:59.000Z")).alerted).toEqual({ push: 0, sms: 0 });
    expect((await at("2026-11-19T06:02:00.000Z")).alerted).toEqual({ push: 0, sms: 1 });
    expect(await alert("staff-rektor", "sms")).not.toBeNull();
    expect((await at("2026-11-19T06:05:00.000Z")).alerted).toEqual({ push: 0, sms: 0 });
  });

  it("sends no SMS to rektor once the push is opened", async () => {
    const escalation = await untilEscalated();
    const id = messageId(`${escalation.id}_staff-rektor`, "escalation", "push");
    const push = (await readDoc("message", docRef(db, "message", id)))!;
    await put(db, "message", id, { ...push.data, openedAt: "2026-11-19T06:00:30.000Z" });
    expect((await at("2026-11-19T06:03:00.000Z")).alerted.sms).toBe(0);
  });

  it("sends nothing with the kill switch off", async () => {
    await at("2026-11-19T05:30:00.000Z");
    await setConfig({ dispatchEnabled: false });
    expect((await at("2026-11-19T06:00:00.000Z")).alerted).toEqual({ push: 0, sms: 0 });
    expect(await escalations()).toHaveLength(1);
  });
});

describe("assignManually", () => {
  it("gives the shift to a suggested substitute, closes the escalation and tells her", async () => {
    const escalation = await untilEscalated();
    const chosen = escalation.data.suggestions[0]!.substituteId;
    now = "2026-11-19T06:04:00.000Z";
    const response = await handleAssignManually({ shiftId: SHIFT, substituteId: chosen }, REKTOR, deps());
    expect(response).toEqual({ assigned: true, refusal: null });

    expect(await shift()).toMatchObject({ status: "manually_assigned", assignedSubstituteId: chosen, assignedAt: now });
    const assignment = await readDoc("assignment", docRef(db, "assignment", `${SHIFT}_${chosen}_manual`));
    expect(assignment!.data).toMatchObject({ source: "manual", offerId: null, substituteId: chosen, confirmedAt: now });

    const closed = (await escalations())[0]!.data;
    expect(closed).toMatchObject({ resolution: "manual_assignment", resolvedBy: "staff-rektor", resolvedAt: now });
    const task = await readDoc("adminTask", docRef(db, "adminTask", `${escalation.id}_escalation`));
    expect(task!.data).toMatchObject({ status: "done", resolvedBy: "staff-rektor" });

    const notice = await readDoc("message", docRef(db, "message", `${SHIFT}_${chosen}_manual_assigned_sms`));
    expect(notice!.data.body).toBe(
      "Du er satt opp som vikar tor 19.11 kl 08:30-14:00, 5A, Bjørkelia skole. Ta kontakt med skolen om noe ikke stemmer.",
    );
    expect((await at("2026-11-19T06:06:00.000Z")).alerted).toEqual({ push: 0, sms: 0 });
  });

  it("lets a phone call overrule a no in the app", async () => {
    await untilEscalated();
    now = "2026-11-19T06:04:00.000Z";
    expect(await handleAssignManually({ shiftId: SHIFT, substituteId: decliner }, REKTOR, deps())).toEqual({
      assigned: true,
      refusal: null,
    });
  });

  it("refuses a substitute without a police certificate (rule 10)", async () => {
    const escalation = await untilEscalated();
    const chosen = escalation.data.suggestions[0]!.substituteId;
    const substitute = (await readDoc("substitute", docRef(db, "substitute", chosen)))!;
    await put(db, "substitute", chosen, {
      ...substitute.data,
      qualifications: { ...substitute.data.qualifications, policeCertificate: null },
    });
    now = "2026-11-19T06:04:00.000Z";
    expect(await handleAssignManually({ shiftId: SHIFT, substituteId: chosen }, REKTOR, deps())).toEqual({
      assigned: false,
      refusal: "police_certificate",
    });
    expect((await shift()).status).toBe("escalated");
  });

  it("refuses someone outside the pool", async () => {
    await untilEscalated();
    expect((await handleAssignManually({ shiftId: SHIFT, substituteId: "sub-unknown" }, REKTOR, deps())).refusal).toBe(
      "not_in_pool",
    );
  });

  // Step 11B: at any time, not only after escalation (decisions/0021).
  it("assigns before the deadline: the open offers close without a message", async () => {
    await at("2026-11-19T05:30:00.000Z");
    const sent = (await offers()).filter((o) => o.data.status === "sent");
    const chosen = sent[0]!.data.substituteId;
    const before = new Set((await readQuery("message", collection(db, "message"))).map((m) => m.id));
    now = "2026-11-19T05:40:00.000Z";

    expect(await handleAssignManually({ shiftId: SHIFT, substituteId: chosen }, REKTOR, deps())).toEqual({
      assigned: true,
      refusal: null,
    });
    expect((await shift()).status).toBe("manually_assigned");
    const after = await offers();
    expect(after.filter((o) => o.data.status === "sent")).toEqual([]);
    expect(after.filter((o) => o.data.status === "queued")).toEqual([]);
    expect(after.filter((o) => o.data.status === "superseded")).toHaveLength(sent.length);
    expect(await escalations()).toEqual([]);
    // Only the confirmation to the one assigned.
    const messages = await readQuery("message", collection(db, "message"));
    const fresh = messages.filter((m) => !before.has(m.id));
    expect(fresh.map((m) => [m.data.kind, m.data.recipientId])).toEqual([["assigned", chosen]]);
  });

  it("refuses while a substitute is taking it, and when it is covered", async () => {
    await at("2026-11-19T05:30:00.000Z");
    const [first, second] = (await offers()).filter((o) => o.data.status === "sent");
    now = "2026-11-19T05:35:00.000Z";
    await claimShift(
      deps(),
      { tenantId: "fjellvik", substituteId: first!.data.substituteId },
      { offerId: first!.id, idempotencyKey: "kari-claim-0001" },
    );
    expect((await shift()).status).toBe("claimed");
    const answer = await handleAssignManually({ shiftId: SHIFT, substituteId: second!.data.substituteId }, REKTOR, deps());
    expect(answer).toEqual({ assigned: false, refusal: "claimed" });

    await at("2026-11-19T05:38:00.000Z");
    expect((await shift()).status).toBe("confirmed");
    const covered = await handleAssignManually({ shiftId: SHIFT, substituteId: second!.data.substituteId }, REKTOR, deps());
    expect(covered).toEqual({ assigned: false, refusal: "not_open" });
  });

  it("is only for admins at the school", async () => {
    await untilEscalated();
    await expect(handleAssignManually({ shiftId: SHIFT, substituteId: decliner }, substituteAuth(decliner), deps())).rejects.toThrow(
      /administrator/,
    );
    await expect(
      handleAssignManually({ shiftId: SHIFT, substituteId: decliner }, staffAuth("staff-rektor", true, ["nordli"]), deps()),
    ).rejects.toThrow(/administrator/);
    await expect(handleAssignManually({ shiftId: SHIFT, substituteId: decliner }, staffAuth("staff-6a"), deps())).rejects.toThrow(
      /administrator/,
    );
  });
});

describe("sendNewWave", () => {
  it("asks twice as many, not those who said no, with a new deadline", async () => {
    const escalation = await untilEscalated();
    const before = new Set((await offers()).map((o) => o.id));
    now = "2026-11-19T06:04:00.000Z";
    const response = await handleSendNewWave({ shiftId: SHIFT }, REKTOR, deps());
    expect(response.sent).toBe(true);

    // 07:04 local, 86 minutes before start: urgent, wave size 6, so 12. Deadline 15 minutes.
    expect(response.offers).toBeGreaterThan(6);
    expect(response.offers).toBeLessThanOrEqual(12);
    expect(await shift()).toMatchObject({ status: "offering", deadlineAt: "2026-11-19T06:19:00.000Z" });
    expect((await escalations()).find((e) => e.id === escalation.id)!.data.resolution).toBe("new_wave");

    const added = (await offers()).filter((o) => !before.has(o.id));
    expect(added).toHaveLength(response.offers);
    expect(added.some((o) => o.data.substituteId === decliner)).toBe(false);
    // Someone who never answered may be asked again, with an offer of her own.
    for (const offer of added.filter((o) => o.id.includes("_w"))) {
      expect(offer.id).toBe(`${SHIFT}_${offer.data.substituteId}_w${offer.data.wave}`);
    }

    // The next tick sends them.
    expect((await at("2026-11-19T06:05:00.000Z")).dispatched.sent).toHaveLength(response.offers);
  });

  it("escalates again at the new deadline, with a package of its own", async () => {
    const first = await untilEscalated();
    now = "2026-11-19T06:04:00.000Z";
    await handleSendNewWave({ shiftId: SHIFT }, REKTOR, deps());
    await at("2026-11-19T06:05:00.000Z");
    await at("2026-11-19T06:19:00.000Z");
    const all = await escalations();
    expect(all).toHaveLength(2);
    expect(all.find((e) => e.id !== first.id)!.data.resolution).toBeNull();
  });

  it("does nothing for a shift that is not escalated", async () => {
    now = "2026-11-19T05:40:00.000Z";
    expect(await handleSendNewWave({ shiftId: SHIFT }, REKTOR, deps())).toEqual({ sent: false, offers: 0 });
  });
});

describe("resolveEscalation", () => {
  it("marks the shift as solved inside the school, with the category", async () => {
    const escalation = await untilEscalated();
    now = "2026-11-19T06:04:00.000Z";
    expect(await handleResolveEscalation({ shiftId: SHIFT, resolution: "internal_staff" }, REKTOR, deps())).toEqual({
      resolved: true,
    });
    expect((await shift()).status).toBe("unfilled");
    expect((await escalations())[0]!.data).toMatchObject({ resolution: "internal_staff", resolvedBy: "staff-rektor" });
    expect((await readDoc("adminTask", docRef(db, "adminTask", `${escalation.id}_escalation`)))!.data.status).toBe("done");
    expect(await handleResolveEscalation({ shiftId: SHIFT, resolution: "merged_groups" }, REKTOR, deps())).toEqual({
      resolved: false,
    });
  });
});

describe("withdrawing the absence while escalated", () => {
  it("withdraws the shift and closes the escalation as withdrawn", async () => {
    const escalation = await untilEscalated();
    now = "2026-11-19T06:04:00.000Z";
    await handleWithdrawAbsence({ absenceId: "abs-eva" }, staffAuth("staff-5a"), deps());
    expect((await shift()).status).toBe("withdrawn");
    expect((await escalations())[0]!.data).toMatchObject({ resolution: "withdrawn", resolvedBy: "staff-5a" });
    expect((await readDoc("adminTask", docRef(db, "adminTask", `${escalation.id}_escalation`)))!.data.status).toBe("done");
    expect((await at("2026-11-19T06:06:00.000Z")).alerted).toEqual({ push: 0, sms: 0 });
  });
});
