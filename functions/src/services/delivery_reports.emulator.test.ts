import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { handleDeliveryReport } from "../callables/delivery_report";
import { collection, docRef } from "../data/collections";
import { readDoc, readQuery } from "../data/docs";
import type { Clock } from "../domain/clock";
import type { DeliveryReport, SmsGateway } from "../dispatch/gateways";
import type { Message } from "../generated/types";
import { put, testDb } from "../testing/emulator";

// Delivery reports (plan 8.4). The provider comes in step 12, so a stand-in
// gateway reads a simple body: { reports: DeliveryReport[] }.

const t = testDb("delivery-reports");
const { db } = t;
const now = "2026-11-19T06:10:00.000Z";
const clock: Clock = { now: () => new Date(now) };

const sms: SmsGateway = {
  name: "log",
  send: () => Promise.resolve({ status: "sent", providerMessageId: "x" }),
  parseDeliveryReport: (body) => ((body as { reports?: DeliveryReport[] }).reports ?? []),
};
const KEY = "hemmelig-nokkel-123";
const deps = () => ({ db, clock, sms, webhookKey: KEY });
const post = (body: unknown, key: string | undefined = KEY) =>
  handleDeliveryReport({ method: "POST", key, body }, deps());
const postWithoutKey = (body: unknown) => handleDeliveryReport({ method: "POST", key: undefined, body }, deps());

function message(n: number, overrides: Partial<Message> = {}): Message {
  return {
    tenantId: "fjellvik",
    schoolId: "bjorkelia",
    kind: "offer",
    channel: "sms",
    offerId: `o${n}`,
    shiftId: `s${n}`,
    recipientKind: "substitute",
    recipientId: "sub-kari",
    to: "+4700000201",
    title: null,
    body: "Vikar tor 19.11",
    segments: 1,
    gateway: "log",
    status: "sent",
    providerMessageId: `p${n}`,
    error: null,
    createdAt: `2026-11-19T06:0${n}:00.000Z`,
    sentAt: `2026-11-19T06:0${n}:01.000Z`,
    deliveredAt: null,
    openedAt: null,
    ...overrides,
  };
}

const failed = (n: number): DeliveryReport => ({
  providerMessageId: `p${n}`,
  status: "failed",
  at: now,
  error: "unknown_subscriber",
});

beforeEach(async () => {
  await t.clear();
  for (const n of [1, 2, 3]) {
    await put(db, "message", `m${n}`, message(n));
  }
});
afterAll(() => t.close());

describe("smsDeliveryReport", () => {
  it("answers nobody without the shared secret, and refuses a wrong one", async () => {
    expect((await postWithoutKey({ reports: [] })).status).toBe(404);
    expect((await post({ reports: [] }, "feil")).status).toBe(403);
    expect((await handleDeliveryReport({ method: "POST", key: KEY, body: {} }, { ...deps(), webhookKey: undefined })).status).toBe(404);
  });

  it("marks a message delivered, to the second", async () => {
    const response = await post({ reports: [{ providerMessageId: "p1", status: "delivered", at: "2026-11-19T06:01:04.000Z", error: null }] });
    expect(response.status).toBe(200);
    expect((await readDoc("message", docRef(db, "message", "m1")))!.data).toMatchObject({
      status: "delivered",
      deliveredAt: "2026-11-19T06:01:04.000Z",
    });
  });

  it("never turns a delivered message into a failed one", async () => {
    await post({ reports: [{ providerMessageId: "p1", status: "delivered", at: now, error: null }] });
    await post({ reports: [failed(1)] });
    expect((await readDoc("message", docRef(db, "message", "m1")))!.data.status).toBe("delivered");
  });

  it("counts reports for messages it does not know", async () => {
    const response = await post({ reports: [failed(9)] });
    expect(JSON.parse(response.body)).toMatchObject({ updated: 0, unknown: 1 });
  });

  it("flags a substitute after three failed SMS in a row (plan 8.4)", async () => {
    await post({ reports: [failed(1), failed(2)] });
    expect(await readQuery("adminTask", collection(db, "adminTask"))).toEqual([]);
    const response = await post({ reports: [failed(3)] });
    expect(JSON.parse(response.body)).toMatchObject({ flagged: ["sub-kari"] });
    const task = await readDoc("adminTask", docRef(db, "adminTask", "sub-kari_delivery_failures"));
    expect(task!.data).toMatchObject({ kind: "delivery_failures", status: "open", substituteId: "sub-kari" });
    expect((await readDoc("message", docRef(db, "message", "m3")))!.data.error).toBe("unknown_subscriber");
  });

  it("does not flag when a later SMS got through", async () => {
    await put(db, "message", "m4", message(4, { status: "delivered" }));
    await post({ reports: [failed(1), failed(2), failed(3)] });
    expect(await readQuery("adminTask", collection(db, "adminTask"))).toEqual([]);
  });
});
