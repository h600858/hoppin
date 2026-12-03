import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { handleAnswerPage } from "../callables/answer_page";
import { handleRegisterPushToken } from "../callables/register_push_token";
import { collection, docRef } from "../data/collections";
import { type Doc, readDoc, readQuery } from "../data/docs";
import type { Clock } from "../domain/clock";
import type { Absence, Message, Offer, SchoolConfig } from "../generated/types";
import { substituteAuth } from "../testing/auth";
import { put, seedBjorkelia, testDb } from "../testing/emulator";
import { type RecordingGateways, recordingGateways } from "../testing/gateways";
import { buildShiftsForAbsence } from "./build_shifts";
import { messageId, notifyOfferClosed } from "./dispatch";
import { tickSchool } from "./tick";

// Step 8A through a morning at Bjørkelia. Eva Fjeld (5A) reports Wednesday
// 21:30 that she is away all of Thursday, as in the tick test. Wave 1 is
// matched at 21:32, in quiet hours, and waits for 06:30 (05:30 UTC). At
// 06:30 the shift starts in two hours: normal urgency, push first.
//
// One substitute in wave 1 has the app (a registered device). The other two
// only get SMS. Only one of their numbers is on the SMS whitelist (rule 7).

const t = testDb("dispatch");
const { db } = t;

let now = "";
const clock: Clock = { now: () => new Date(now) };
let gateways: RecordingGateways;
const deps = () => ({ db, clock, gateways, linkBase: "innhopp.no/s/" });

const SHIFT = "abs-eva_2026-11-19_laerer";
const COMMENT = "Kurs hos Statsforvalteren";

async function at(instant: string) {
  now = instant;
  return tickSchool(deps(), "bjorkelia");
}

const offers = async () =>
  (await readQuery("offer", collection(db, "offer").where("shiftId", "==", SHIFT))).sort((a, b) =>
    a.id < b.id ? -1 : 1,
  );
const messages = async () => readQuery("message", collection(db, "message"));
const messageOf = async (offerId: string, channel: "push" | "sms") =>
  (await readDoc("message", docRef(db, "message", messageId(offerId, "offer", channel))))?.data ?? null;
const codeIn = (sms: Message) => /innhopp\.no\/s\/([A-Za-z0-9]{8})$/.exec(sms.body)![1]!;

async function phoneOf(substituteId: string): Promise<string> {
  return (await readDoc("substitute", docRef(db, "substitute", substituteId)))!.data.phone;
}

async function setConfig(change: Partial<SchoolConfig>) {
  const config = (await readDoc("schoolConfig", docRef(db, "schoolConfig", "bjorkelia")))!;
  await put(db, "schoolConfig", "bjorkelia", { ...config.data, ...change });
}

/** Wave 1 at 21:32, and a device for the first substitute in it. */
let withApp: Doc<Offer>;
let smsOnly: Doc<Offer>[];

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
    comment: COMMENT,
    substituteNote: null,
    source: "staff",
    status: "active",
    reportedAt: now,
    reportedBy: "staff-5a",
  };
  await put(db, "absence", "abs-eva", absence);
  await buildShiftsForAbsence(deps(), "abs-eva");
  await at("2026-11-18T20:32:00.000Z");

  const wave = await offers();
  expect(wave).toHaveLength(3);
  [withApp, ...smsOnly] = wave as [Doc<Offer>, ...Doc<Offer>[]];
  await handleRegisterPushToken(
    { idType: "fid", token: `fid-${withApp.data.substituteId}`, platform: "android" },
    substituteAuth(withApp.data.substituteId),
    deps(),
  );
  // The first SMS-only substitute is on the whitelist, the second is not.
  gateways = recordingGateways([await phoneOf(smsOnly[0]!.data.substituteId)]);
});
afterAll(() => t.close());

describe("sending wave 1", () => {
  it("sends nothing in quiet hours", async () => {
    expect((await at("2026-11-19T05:00:00.000Z")).dispatched.sent).toEqual([]);
    expect((await offers()).every((o) => o.data.status === "queued")).toBe(true);
    expect(await messages()).toEqual([]);
  });

  it("sends at 06:30: push to the one with the app, SMS to the others", async () => {
    const summary = await at("2026-11-19T05:30:00.000Z");
    expect(summary.dispatched.sent.sort()).toEqual((await offers()).map((o) => o.id).sort());

    for (const offer of await offers()) {
      expect(offer.data).toMatchObject({ status: "sent", sentAt: "2026-11-19T05:30:00.000Z" });
    }
    expect((await readDoc("offer", docRef(db, "offer", withApp.id)))!.data.channel).toBe("push");

    const push = await messageOf(withApp.id, "push");
    expect(push).toMatchObject({
      kind: "offer",
      status: "logged",
      title: "Vikar tor 19.11 kl 08:30–14:00",
      recipientId: withApp.data.substituteId,
      to: null,
    });
    expect(await messageOf(withApp.id, "sms")).toBeNull();
    expect(gateways.push_sent).toHaveLength(1);
    expect(gateways.push_sent[0]!.data).toEqual({ kind: "offer", offerId: withApp.id, shiftId: SHIFT });

    for (const offer of smsOnly) {
      const sms = (await messageOf(offer.id, "sms"))!;
      expect(sms.body).toMatch(/^Vikar tor 19\.11 kl 08:30-14:00, 5A .*Bjørkelia skole\. Svar: innhopp\.no\/s\/[A-Za-z0-9]{8}$/);
      expect(sms).toMatchObject({ segments: 1, to: await phoneOf(offer.data.substituteId) });
      const link = await readDoc("shortLink", docRef(db, "shortLink", codeIn(sms)));
      expect(link!.data).toMatchObject({ offerId: offer.id, substituteId: offer.data.substituteId, usedAt: null });
      expect(link!.data.expiresAt).toBe("2026-11-19T13:00:00.000Z");
    }
  });

  it("lets SMS reach only numbers on the whitelist outside prod (rule 7)", async () => {
    await at("2026-11-19T05:30:00.000Z");
    const [listed, unlisted] = smsOnly;
    expect(gateways.sms_sent.map((s) => s.to)).toEqual([await phoneOf(listed!.data.substituteId)]);
    expect((await messageOf(listed!.id, "sms"))!.status).toBe("logged");
    expect((await messageOf(unlisted!.id, "sms"))!.status).toBe("blocked");
  });

  it("never names the absent person or repeats the comment (rule 11)", async () => {
    await at("2026-11-19T05:30:00.000Z");
    const all = JSON.stringify((await messages()).map((m) => [m.data.title, m.data.body]));
    expect(all).not.toContain("Eva");
    expect(all).not.toContain("Fjeld");
    expect(all).not.toContain("Statsforvalteren");
  });

  it("sends each message once, however often the tick runs", async () => {
    await at("2026-11-19T05:30:00.000Z");
    await at("2026-11-19T05:30:00.000Z");
    await at("2026-11-19T05:31:00.000Z");
    expect(await messages()).toHaveLength(3);
    expect(gateways.push_sent).toHaveLength(1);
  });
});

describe("the SMS fallback", () => {
  it("sends SMS when the push is not opened within two minutes", async () => {
    await at("2026-11-19T05:30:00.000Z");
    expect((await at("2026-11-19T05:31:59.000Z")).dispatched.fallback).toEqual([]);
    expect((await at("2026-11-19T05:32:00.000Z")).dispatched.fallback).toEqual([withApp.id]);
    const sms = (await messageOf(withApp.id, "sms"))!;
    expect(sms.body).toMatch(/Svar: innhopp\.no\/s\/[A-Za-z0-9]{8}$/);
    expect(await readDoc("shortLink", docRef(db, "shortLink", codeIn(sms)))).not.toBeNull();
  });

  it("sends no SMS when the push was opened", async () => {
    await at("2026-11-19T05:30:00.000Z");
    const push = (await messageOf(withApp.id, "push"))!;
    await put(db, "message", messageId(withApp.id, "offer", "push"), { ...push, openedAt: "2026-11-19T05:30:40.000Z" });
    expect((await at("2026-11-19T05:33:00.000Z")).dispatched.fallback).toEqual([]);
    expect(await messageOf(withApp.id, "sms")).toBeNull();
  });

  it("sends SMS at once when the push failed", async () => {
    gateways.failPush = true;
    await at("2026-11-19T05:30:00.000Z");
    expect((await messageOf(withApp.id, "push"))!.status).toBe("failed");
    expect((await at("2026-11-19T05:30:30.000Z")).dispatched.fallback).toEqual([withApp.id]);
  });

  it("removes a device FCM says is gone", async () => {
    gateways.goneDevices.add(`fid-${withApp.data.substituteId}`);
    await at("2026-11-19T05:30:00.000Z");
    expect(await readQuery("pushToken", collection(db, "pushToken"))).toEqual([]);
  });
});

describe("answering through the SMS link", () => {
  async function linkOf(offer: Doc<Offer>) {
    return codeIn((await messageOf(offer.id, "sms"))!);
  }
  const get = (code: string) => handleAnswerPage({ method: "GET", path: `/s/${code}`, body: undefined }, deps());
  const post = (code: string, action: string, key = "link-key-0001") =>
    handleAnswerPage({ method: "POST", path: `/s/${code}`, body: { action, key } }, deps());

  it("shows the offer, answers only on a button, and confirms after the undo window", async () => {
    await at("2026-11-19T05:30:00.000Z");
    const offer = smsOnly[0]!;
    const code = await linkOf(offer);

    now = "2026-11-19T05:31:00.000Z";
    const page = await get(code);
    expect(page.status).toBe(200);
    expect(page.headers["Referrer-Policy"]).toBe("no-referrer");
    expect(page.body).toContain("Kan du ta");
    expect(page.body).toContain("Ja, jeg tar den");
    // Opening is not answering.
    expect((await readDoc("offer", docRef(db, "offer", offer.id)))!.data.status).toBe("sent");

    const yes = await post(code, "yes");
    expect(yes).toMatchObject({ status: 303, headers: { Location: `./${code}` } });
    expect((await readDoc("offer", docRef(db, "offer", offer.id)))!.data.status).toBe("accepted");
    expect((await readDoc("shift", docRef(db, "shift", SHIFT)))!.data).toMatchObject({
      status: "claimed",
      assignedSubstituteId: offer.data.substituteId,
    });
    expect((await readDoc("shortLink", docRef(db, "shortLink", code)))!.data.usedAt).toBe(now);

    const after = await get(code);
    expect(after.body).toContain("Oppdraget er ditt");
    expect(after.body).toContain('value="undo"');

    // A double tap with the same key changes nothing.
    expect((await post(code, "yes")).status).toBe(303);

    // 06:32: the undo window is over, the tick confirms.
    expect((await at("2026-11-19T05:32:00.000Z")).confirm).toEqual([offer.id]);
    expect((await get(code)).body).not.toContain('value="undo"');
  });

  it("takes a no, and a no for the whole day", async () => {
    await at("2026-11-19T05:30:00.000Z");
    now = "2026-11-19T05:31:00.000Z";
    const [first, second] = smsOnly;
    await post(await linkOf(first!), "no");
    await post(await linkOf(second!), "no_day");
    expect((await readDoc("offer", docRef(db, "offer", first!.id)))!.data.status).toBe("declined");
    expect((await readDoc("offer", docRef(db, "offer", second!.id)))!.data.status).toBe("declined");
    const dayOff = await readQuery(
      "availability",
      collection(db, "availability").where("substituteId", "==", second!.data.substituteId),
    );
    expect(dayOff).toHaveLength(1);
    expect((await get(await linkOf(first!))).body).toContain("Takk for svar");
  });

  it("lets a yes be undone within the window", async () => {
    await at("2026-11-19T05:30:00.000Z");
    const code = await linkOf(smsOnly[0]!);
    now = "2026-11-19T05:31:00.000Z";
    await post(code, "yes");
    now = "2026-11-19T05:31:30.000Z";
    await post(code, "undo");
    expect((await readDoc("offer", docRef(db, "offer", smsOnly[0]!.id)))!.data.status).toBe("undone");
    expect((await get(code)).body).toContain("Du har angret");
  });

  it("shows the gone page for unknown, malformed and expired links", async () => {
    await at("2026-11-19T05:30:00.000Z");
    expect((await get("K7m2pQx4")).status).toBe(404);
    expect((await get("../../x")).status).toBe(404);
    expect((await post("K7m2pQx4", "yes")).status).toBe(404);
    const code = await linkOf(smsOnly[0]!);
    now = "2026-11-19T13:00:00.000Z";
    expect((await get(code)).status).toBe(404);
  });

  it("refuses a POST without a known action or a proper key", async () => {
    await at("2026-11-19T05:30:00.000Z");
    const code = await linkOf(smsOnly[0]!);
    expect((await post(code, "maybe")).status).toBe(400);
    expect((await post(code, "yes", "short")).status).toBe(400);
    expect((await readDoc("offer", docRef(db, "offer", smsOnly[0]!.id)))!.data.status).toBe("sent");
  });
});

describe("when the shift is taken", () => {
  it("tells the others by push, never by SMS (plan 8.1 step 5)", async () => {
    await at("2026-11-19T05:30:00.000Z");
    now = "2026-11-19T05:31:00.000Z";
    const winner = smsOnly[0]!;
    await handleAnswerPage(
      { method: "POST", path: `/s/${codeIn((await messageOf(winner.id, "sms"))!)}`, body: { action: "yes", key: "taken-key-01" } },
      deps(),
    );
    await at("2026-11-19T05:32:00.000Z");

    // onOfferWritten runs these in a real project.
    for (const before of [withApp, ...smsOnly.slice(1)]) {
      const after = (await readDoc("offer", docRef(db, "offer", before.id)))!;
      expect(after.data.status).toBe("superseded");
      await notifyOfferClosed(deps(), before.id, { ...before.data, status: "sent" }, after.data);
    }
    const closed = (await messages()).filter((m) => m.data.kind === "offer_closed");
    expect(closed.map((m) => [m.data.recipientId, m.data.channel, m.data.title])).toEqual([
      [withApp.data.substituteId, "push", "Oppdraget tor 19.11 er tatt"],
    ]);
  });

  it("tells nobody when dispatch is switched off", async () => {
    await at("2026-11-19T05:30:00.000Z");
    await setConfig({ dispatchEnabled: false });
    const sent = (await readDoc("offer", docRef(db, "offer", withApp.id)))!.data;
    expect(await notifyOfferClosed(deps(), withApp.id, sent, { ...sent, status: "superseded" })).toBe(false);
  });
});

describe("the safety catches", () => {
  it("sends nothing with the kill switch off, and matching goes on", async () => {
    await setConfig({ dispatchEnabled: false });
    const summary = await at("2026-11-19T05:30:00.000Z");
    expect(summary.dispatched).toEqual({ sent: [], fallback: [], blocked: [], smsCapReached: false });
    expect((await offers()).every((o) => o.data.status === "queued")).toBe(true);
    expect(await messages()).toEqual([]);
    expect((await at("2026-11-19T06:00:00.000Z")).escalate).toEqual([SHIFT]);
  });

  it("stops at maxSmsPerDay, keeps sending push, and gives the school a task", async () => {
    await setConfig({ maxSmsPerDay: 1 });
    const summary = await at("2026-11-19T05:30:00.000Z");
    expect(summary.dispatched.smsCapReached).toBe(true);
    expect(summary.dispatched.sent).toHaveLength(2);
    expect((await messages()).filter((m) => m.data.channel === "sms")).toHaveLength(1);
    expect(await messageOf(withApp.id, "push")).not.toBeNull();
    expect((await offers()).filter((o) => o.data.status === "queued")).toHaveLength(1);
    const task = await readDoc("adminTask", docRef(db, "adminTask", "bjorkelia-2026-11-19_sms_cap_reached"));
    expect(task!.data).toMatchObject({ kind: "sms_cap_reached", status: "open" });
  });

  it("stops a message that would repeat the absence comment, and gives the school a task (rule 11)", async () => {
    const absence = (await readDoc("absence", docRef(db, "absence", "abs-eva")))!;
    await put(db, "absence", "abs-eva", { ...absence.data, comment: "Bjørkelia skole" });
    const summary = await at("2026-11-19T05:30:00.000Z");
    expect(summary.dispatched.sent).toEqual([]);
    expect(summary.dispatched.blocked).toHaveLength(3);
    expect(await messages()).toEqual([]);
    expect(gateways.sms_sent).toEqual([]);
    const tasks = await readQuery("adminTask", collection(db, "adminTask").where("kind", "==", "message_blocked"));
    expect(tasks).toHaveLength(3);
    expect(JSON.stringify(tasks)).not.toContain("Bjørkelia skole");
  });
});
