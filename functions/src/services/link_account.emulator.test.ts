import { getAuth } from "firebase-admin/auth";
import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { handleLinkAccount } from "../callables/link_account";
import { firebaseAuthAdmin } from "../data/auth_admin";
import { collection, docRef } from "../data/collections";
import { readDoc, readQuery } from "../data/docs";
import { fixedClock } from "../domain/clock";
import { clearAuthEmulator, put, seedBjorkelia, testDb } from "../testing/emulator";
import { NOW } from "../testing/matching_builders";
import { personFrom, syncClaims } from "./sync_claims";

// Login against the Firestore and Auth emulators (step 6). Bjørkelia's
// people have made-up numbers: Kari (substitute) +4700000101, Anne (5A)
// +4700000007, the principal +4700000001.

const t = testDb("link-account");
const { db } = t;
const auth = getAuth(t.app);
const deps = { db, clock: fixedClock(new Date(NOW)), auth: firebaseAuthAdmin(t.app) };

/** A login as the Auth emulator would make it after phone and code. */
async function login(uid: string, phoneNumber: string) {
  await auth.createUser({ uid, phoneNumber });
  return { uid, token: { phone_number: phoneNumber, sub: uid } };
}

const claimsOf = async (uid: string) => (await auth.getUser(uid)).customClaims ?? {};

beforeEach(async () => {
  await t.clear();
  await clearAuthEmulator(t.projectId);
  await seedBjorkelia(db);
});
afterAll(() => t.close());

describe("linkAccount", () => {
  it("links Kari as a substitute: claims on the login, authUid on her profile", async () => {
    const kari = await login("uid-kari", "+4700000101");
    expect(await handleLinkAccount({}, kari, deps)).toEqual({ ok: true, role: "substitute", admin: false });

    expect(await claimsOf("uid-kari")).toEqual({
      tenantId: "fjellvik",
      schoolIds: ["bjorkelia"],
      role: "substitute",
      substituteId: "sub-kari",
      admin: false,
    });
    expect((await readDoc("substitute", docRef(db, "substitute", "sub-kari")))!.data.authUid).toBe("uid-kari");
  });

  it("links the principal as admin and Anne as staff", async () => {
    expect(await handleLinkAccount(null, await login("uid-rektor", "+4700000001"), deps)).toEqual({
      ok: true,
      role: "staff",
      admin: true,
    });
    expect(await handleLinkAccount({}, await login("uid-anne", "+4700000007"), deps)).toEqual({
      ok: true,
      role: "staff",
      admin: false,
    });
    expect(await claimsOf("uid-anne")).toMatchObject({ role: "staff", staffId: "staff-5a", admin: false });
  });

  it("is harmless twice", async () => {
    const kari = await login("uid-kari", "+4700000101");
    await handleLinkAccount({}, kari, deps);
    expect(await handleLinkAccount({}, kari, deps)).toEqual({ ok: true, role: "substitute", admin: false });
  });

  it("says ikke_registrert for an unknown number and gives no claims", async () => {
    const stranger = await login("uid-x", "+4799999999");
    expect(await handleLinkAccount({}, stranger, deps)).toEqual({ ok: false, reason: "ikke_registrert" });
    expect(await claimsOf("uid-x")).toEqual({});
  });

  it("says ingen_tilgang for a substitute who has left", async () => {
    // Randi (+4700000115) has status left in the seed.
    expect(await handleLinkAccount({}, await login("uid-randi", "+4700000115"), deps)).toEqual({
      ok: false,
      reason: "ingen_tilgang",
    });
  });

  it("does not guess when a number is both staff and substitute, and asks the admin", async () => {
    const assistant = (await readDoc("staff", docRef(db, "staff", "staff-ass-1")))!.data;
    const kari = (await readDoc("substitute", docRef(db, "substitute", "sub-kari")))!.data;
    await put(db, "substitute", "sub-kari", { ...kari, phone: assistant.phone });

    const both = await login("uid-both", assistant.phone);
    expect(await handleLinkAccount({}, both, deps)).toEqual({ ok: false, reason: "flere_roller" });
    expect(await claimsOf("uid-both")).toEqual({});

    const tasks = await readQuery("adminTask", collection(db, "adminTask"));
    expect(tasks.map((task) => task.data)).toMatchObject([
      { kind: "ambiguous_login", status: "open", staffId: "staff-ass-1", substituteId: "sub-kari" },
    ]);
    // No phone number on the task.
    expect(JSON.stringify(tasks)).not.toContain(assistant.phone);
  });

  it("refuses a call without login, and a login without a phone number", async () => {
    await expect(handleLinkAccount({}, undefined, deps)).rejects.toMatchObject({ code: "unauthenticated" });
    await expect(handleLinkAccount({}, { uid: "u1", token: {} }, deps)).rejects.toMatchObject({
      code: "failed-precondition",
    });
    await expect(handleLinkAccount({ phone: "+4700000101" }, await login("uid-k", "+4700000101"), deps)).rejects.toMatchObject({
      code: "invalid-argument",
    });
  });
});

describe("syncClaims (the triggers)", () => {
  async function linkedKari() {
    await handleLinkAccount({}, await login("uid-kari", "+4700000101"), deps);
    const snap = await docRef(db, "substitute", "sub-kari").get();
    return personFrom("substitute", "sub-kari", snap)!;
  }

  it("gives Kari a new school when the register changes", async () => {
    const before = await linkedKari();
    if (before.kind !== "substitute") throw new Error("expected a substitute");
    const after = { ...before, data: { ...before.data, schoolIds: ["bjorkelia", "nordli"] } };
    await syncClaims(deps.auth, before, after);
    expect(await claimsOf("uid-kari")).toMatchObject({ schoolIds: ["bjorkelia", "nordli"] });
  });

  it("takes away access and signs out everywhere when Kari leaves", async () => {
    const before = await linkedKari();
    if (before.kind !== "substitute") throw new Error("expected a substitute");
    const after = { ...before, data: { ...before.data, status: "left" as const } };
    await syncClaims(deps.auth, before, after);
    expect(await claimsOf("uid-kari")).toEqual({});
    expect((await auth.getUser("uid-kari")).tokensValidAfterTime).toBeDefined();
  });
});
