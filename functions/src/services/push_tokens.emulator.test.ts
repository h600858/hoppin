import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { handleRegisterPushToken } from "../callables/register_push_token";
import { collection, docRef } from "../data/collections";
import { readDoc, readQuery } from "../data/docs";
import type { Clock } from "../domain/clock";
import { staffAuth, substituteAuth } from "../testing/auth";
import { testDb } from "../testing/emulator";
import { devicesOf, pushTokenId } from "./push_tokens";

const t = testDb("push-tokens");
const { db } = t;
let now = "2026-11-18T19:00:00.000Z";
const clock: Clock = { now: () => new Date(now) };
const deps = { db, clock };

const KARI_PHONE = { idType: "fid", token: "fid-phone-1", platform: "android" };

beforeEach(() => t.clear());
afterAll(() => t.close());

describe("registerPushToken", () => {
  it("stores the device for the caller, from the login and never from the request", async () => {
    expect(await handleRegisterPushToken(KARI_PHONE, substituteAuth("sub-kari"), deps)).toEqual({ ok: true });
    const stored = await readDoc("pushToken", docRef(db, "pushToken", pushTokenId("fid-phone-1")));
    expect(stored!.data).toEqual({
      tenantId: "fjellvik",
      personKind: "substitute",
      personId: "sub-kari",
      authUid: "uid-sub-kari",
      idType: "fid",
      token: "fid-phone-1",
      platform: "android",
      createdAt: now,
      updatedAt: now,
    });
  });

  it("updates the same device instead of adding a copy", async () => {
    await handleRegisterPushToken(KARI_PHONE, substituteAuth("sub-kari"), deps);
    const first = now;
    now = "2026-11-19T06:00:00.000Z";
    await handleRegisterPushToken(KARI_PHONE, substituteAuth("sub-kari"), deps);
    const all = await readQuery("pushToken", collection(db, "pushToken"));
    expect(all).toHaveLength(1);
    expect(all[0]!.data).toMatchObject({ createdAt: first, updatedAt: now });
  });

  it("moves a phone that changes hands to its new owner", async () => {
    await handleRegisterPushToken(KARI_PHONE, substituteAuth("sub-kari"), deps);
    await handleRegisterPushToken(KARI_PHONE, staffAuth("staff-rektor", true), deps);
    expect((await devicesOf(db, "substitute", ["sub-kari"])).get("sub-kari")).toBeUndefined();
    expect((await devicesOf(db, "staff", ["staff-rektor"])).get("staff-rektor")).toHaveLength(1);
  });

  it("finds every device of a person", async () => {
    await handleRegisterPushToken(KARI_PHONE, substituteAuth("sub-kari"), deps);
    await handleRegisterPushToken({ idType: "token", token: "tok-tablet", platform: "ios" }, substituteAuth("sub-kari"), deps);
    const devices = (await devicesOf(db, "substitute", ["sub-kari", "sub-per"])).get("sub-kari")!;
    expect(devices.map((d) => d.data.token).sort()).toEqual(["fid-phone-1", "tok-tablet"]);
  });

  it("refuses a request without a login or with fields it does not know", async () => {
    await expect(handleRegisterPushToken(KARI_PHONE, undefined, deps)).rejects.toThrow(/logget inn/);
    await expect(
      handleRegisterPushToken({ ...KARI_PHONE, substituteId: "sub-per" }, substituteAuth("sub-kari"), deps),
    ).rejects.toThrow();
    expect(await readQuery("pushToken", collection(db, "pushToken"))).toEqual([]);
  });
});
