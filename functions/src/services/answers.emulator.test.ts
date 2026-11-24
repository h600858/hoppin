import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { handleClaimShift, handleDeclineOffer, handleUndoClaim } from "../callables/answers";
import { collection, docRef, shiftEvents } from "../data/collections";
import { readDoc, readQuery } from "../data/docs";
import type { Clock } from "../domain/clock";
import { dayOffId, offerId } from "../domain/ids";
import type { Offer, Shift } from "../generated/types";
import { staffAuth, substituteAuth } from "../testing/auth";
import { offer } from "../testing/builders";
import { put, seedSchool, testDb } from "../testing/emulator";
import { shift } from "../testing/matching_builders";
import { confirmClaim } from "./answers";

// The substitute's answers against a real Firestore (the emulator), through
// the same handlers the callables use: auth, contract, transaction.
//
// Thursday 19 November. The shift starts 08:30 local (07:30 UTC). Offers were
// sent 06:30 local and expire 07:00 local (06:00 UTC). The clock starts 06:40.

const t = testDb("answers");
const { db } = t;

let now = "2026-11-19T05:40:00.000Z";
const clock: Clock = { now: () => new Date(now) };
const deps = { db, clock };

const SHIFT = "s1";

async function givenShift(overrides: Partial<Shift> = {}) {
  await put(db, "shift", SHIFT, shift({ status: "offering", deadlineAt: "2026-11-19T06:00:00.000Z", ...overrides }));
}

async function givenOffer(substituteId: string, overrides: Partial<Offer> = {}) {
  const id = offerId(SHIFT, substituteId);
  await put(db, "offer", id, offer({ shiftId: SHIFT, substituteId, ...overrides }));
  return id;
}

const claim = (substituteId: string, id: string, key = `key-${substituteId}-${id}`) =>
  handleClaimShift({ offerId: id, idempotencyKey: key }, substituteAuth(substituteId), deps);

const shiftNow = async () => (await readDoc("shift", docRef(db, "shift", SHIFT)))!.data;
const offerNow = async (id: string) => (await readDoc("offer", docRef(db, "offer", id)))!.data;
const events = async () => (await readQuery("shiftEvent", shiftEvents(db, SHIFT))).map((e) => e.data);

beforeEach(async () => {
  now = "2026-11-19T05:40:00.000Z";
  await t.clear();
  await seedSchool(db);
  await givenShift();
});
afterAll(() => t.close());

describe("claimShift", () => {
  it("gives the shift to the first yes, with a 60 second undo window", async () => {
    const id = await givenOffer("sub-kari");
    expect(await claim("sub-kari", id)).toEqual({ ok: true, undoUntil: "2026-11-19T05:41:00.000Z" });

    expect(await shiftNow()).toMatchObject({ status: "claimed", assignedSubstituteId: "sub-kari", assignedAt: now });
    expect(await offerNow(id)).toMatchObject({ status: "accepted", respondedAt: now });
    expect(await events()).toMatchObject([{ from: "offering", to: "claimed", actorId: "sub-kari", offerId: id }]);
  });

  it("tells the second one allerede_tatt and leaves their offer open", async () => {
    const kari = await givenOffer("sub-kari");
    const per = await givenOffer("sub-per");
    await claim("sub-kari", kari);
    expect(await claim("sub-per", per)).toEqual({ ok: false, reason: "allerede_tatt" });
    // Still sent: if Kari undoes, Per can still say yes.
    expect((await offerNow(per)).status).toBe("sent");
  });

  it("gives exactly one of 20 simultaneous yes the shift (rule 5)", { timeout: 60_000 }, async () => {
    const ids: string[] = [];
    for (let i = 1; i <= 20; i++) {
      ids.push(await givenOffer(`sub-${String(i).padStart(2, "0")}`));
    }
    const responses = await Promise.all(
      ids.map((id, i) => claim(`sub-${String(i + 1).padStart(2, "0")}`, id)),
    );

    const winners = responses.filter((r) => r.ok);
    expect(winners).toHaveLength(1);
    expect(responses.filter((r) => !r.ok && r.reason === "allerede_tatt")).toHaveLength(19);

    const winner = ids[responses.findIndex((r) => r.ok)]!;
    const after = await shiftNow();
    expect(after.status).toBe("claimed");
    expect(offerId(SHIFT, after.assignedSubstituteId!)).toBe(winner);
    expect(await events()).toHaveLength(1);
    const accepted = await readQuery("offer", collection(db, "offer").where("status", "==", "accepted"));
    expect(accepted.map((o) => o.id)).toEqual([winner]);
  });

  it("answers the same key with the same answer and no new side effects", async () => {
    const kari = await givenOffer("sub-kari");
    const first = await claim("sub-kari", kari, "same-key-123");
    now = "2026-11-19T05:40:20.000Z";
    const again = await claim("sub-kari", kari, "same-key-123");
    expect(again).toEqual(first);
    expect(await events()).toHaveLength(1);
  });

  it("keeps a rejection too: the same key stays allerede_tatt", async () => {
    const kari = await givenOffer("sub-kari");
    const per = await givenOffer("sub-per");
    await claim("sub-kari", kari);
    expect(await claim("sub-per", per, "per-key-1")).toEqual({ ok: false, reason: "allerede_tatt" });
    await handleUndoClaim({ offerId: kari }, substituteAuth("sub-kari"), deps);
    // The shift is open again, but a replayed key repeats the stored answer.
    expect(await claim("sub-per", per, "per-key-1")).toEqual({ ok: false, reason: "allerede_tatt" });
    // A new tap gets a new key, and Per gets the shift.
    expect((await claim("sub-per", per, "per-key-2")).ok).toBe(true);
  });

  it("refuses a key that was used for another offer", async () => {
    const kari = await givenOffer("sub-kari");
    await claim("sub-kari", kari, "reused-key-1");
    await put(db, "shift", "s2", shift({ status: "offering" }));
    const other = offerId("s2", "sub-kari");
    await put(db, "offer", other, offer({ shiftId: "s2" }));
    await expect(claim("sub-kari", other, "reused-key-1")).rejects.toMatchObject({ code: "invalid-argument" });
  });

  it("marks the offer expired when the yes comes too late", async () => {
    const kari = await givenOffer("sub-kari");
    now = "2026-11-19T06:00:00.000Z";
    expect(await claim("sub-kari", kari)).toEqual({ ok: false, reason: "utloept" });
    expect((await offerNow(kari)).status).toBe("expired");
    expect((await shiftNow()).status).toBe("offering");
  });

  it("says ikke_din for someone else's offer and does not touch it", async () => {
    const per = await givenOffer("sub-per");
    expect(await claim("sub-kari", per)).toEqual({ ok: false, reason: "ikke_din" });
    expect(await claim("sub-kari", "does-not-exist")).toEqual({ ok: false, reason: "ikke_din" });
    expect((await offerNow(per)).status).toBe("sent");
  });

  it("refuses staff, missing login and bad input", async () => {
    const kari = await givenOffer("sub-kari");
    const request = { offerId: kari, idempotencyKey: "key-12345" };
    await expect(handleClaimShift(request, staffAuth("staff-rektor", true), deps)).rejects.toMatchObject({
      code: "permission-denied",
    });
    await expect(handleClaimShift(request, undefined, deps)).rejects.toMatchObject({ code: "unauthenticated" });
    await expect(
      handleClaimShift({ offerId: kari, idempotencyKey: "short" }, substituteAuth("sub-kari"), deps),
    ).rejects.toMatchObject({ code: "invalid-argument" });
  });
});

describe("undoClaim", () => {
  it("gives the shift back within the window, and the substitute is not asked again", async () => {
    const kari = await givenOffer("sub-kari");
    await claim("sub-kari", kari);
    now = "2026-11-19T05:40:59.000Z";
    expect(await handleUndoClaim({ offerId: kari }, substituteAuth("sub-kari"), deps)).toEqual({ ok: true });

    expect(await shiftNow()).toMatchObject({ status: "offering", assignedSubstituteId: null, assignedAt: null });
    expect((await offerNow(kari)).status).toBe("undone");
    expect((await events()).map((e) => e.cause)).toEqual(expect.arrayContaining(["claim", "undo"]));
    // undone is final (decisions/0007).
    expect(await claim("sub-kari", kari, "new-key-after-undo")).toEqual({ ok: false, reason: "utloept" });
    // Undo twice is harmless.
    expect(await handleUndoClaim({ offerId: kari }, substituteAuth("sub-kari"), deps)).toEqual({ ok: true });
  });

  it("refuses after the window and keeps the claim", async () => {
    const kari = await givenOffer("sub-kari");
    await claim("sub-kari", kari);
    now = "2026-11-19T05:41:00.000Z";
    expect(await handleUndoClaim({ offerId: kari }, substituteAuth("sub-kari"), deps)).toEqual({ ok: false });
    expect((await shiftNow()).status).toBe("claimed");
  });

  it("refuses to undo someone else's claim", async () => {
    const kari = await givenOffer("sub-kari");
    await claim("sub-kari", kari);
    expect(await handleUndoClaim({ offerId: kari }, substituteAuth("sub-per"), deps)).toEqual({ ok: false });
    expect((await shiftNow()).status).toBe("claimed");
  });
});

describe("confirmClaim", () => {
  it("locks the claim after the window: confirmed, assignment, the others closed", async () => {
    const kari = await givenOffer("sub-kari");
    const per = await givenOffer("sub-per");
    const lise = await givenOffer("sub-lise", { status: "queued", sentAt: null });
    await claim("sub-kari", kari);

    now = "2026-11-19T05:40:30.000Z";
    expect(await confirmClaim(deps, kari)).toEqual({ kind: "too_early", undoUntil: "2026-11-19T05:41:00.000Z" });
    expect((await shiftNow()).status).toBe("claimed");

    now = "2026-11-19T05:41:00.000Z";
    expect(await confirmClaim(deps, kari)).toEqual({ kind: "confirm" });
    expect((await shiftNow()).status).toBe("confirmed");
    const assignment = await readDoc("assignment", docRef(db, "assignment", kari));
    expect(assignment!.data).toMatchObject({
      substituteId: "sub-kari",
      offerId: kari,
      source: "offer",
      startsAt: "2026-11-19T07:30:00.000Z",
      endsAt: "2026-11-19T09:00:00.000Z",
      confirmedAt: now,
    });
    expect((await offerNow(per)).status).toBe("superseded");
    expect((await offerNow(lise)).status).toBe("withdrawn");
    expect((await offerNow(kari)).status).toBe("accepted");

    expect(await confirmClaim(deps, kari)).toEqual({ kind: "already_confirmed" });
  });

  it("does nothing after an undo", async () => {
    const kari = await givenOffer("sub-kari");
    await claim("sub-kari", kari);
    await handleUndoClaim({ offerId: kari }, substituteAuth("sub-kari"), deps);
    now = "2026-11-19T05:42:00.000Z";
    expect(await confirmClaim(deps, kari)).toEqual({ kind: "not_claimed" });
    expect(await readDoc("assignment", docRef(db, "assignment", kari))).toBeNull();
  });
});

describe("declineOffer", () => {
  it("declines without storing any reason", async () => {
    const kari = await givenOffer("sub-kari");
    expect(await handleDeclineOffer({ offerId: kari, reason: "kan_ikke" }, substituteAuth("sub-kari"), deps)).toEqual({
      ok: true,
    });
    expect(await offerNow(kari)).toMatchObject({ status: "declined", respondedAt: now });
    expect(await readQuery("availability", collection(db, "availability"))).toEqual([]);
  });

  it("marks the rest of the shift's day unavailable with utilgjengelig_hele_dagen", async () => {
    const kari = await givenOffer("sub-kari");
    const request = { offerId: kari, reason: "utilgjengelig_hele_dagen" };
    await handleDeclineOffer(request, substituteAuth("sub-kari"), deps);

    const dayOff = await readDoc("availability", docRef(db, "availability", dayOffId("sub-kari", "2026-11-19")));
    expect(dayOff!.data).toMatchObject({
      substituteId: "sub-kari",
      kind: "unavailable",
      startsAt: now,
      endsAt: "2026-11-19T23:00:00.000Z",
      source: "substitute",
    });

    // Twice is harmless: still one offer declined and one availability.
    await handleDeclineOffer(request, substituteAuth("sub-kari"), deps);
    expect(await readQuery("availability", collection(db, "availability"))).toHaveLength(1);
  });

  it("refuses to turn a yes into a no, and someone else's offer", async () => {
    const kari = await givenOffer("sub-kari");
    await claim("sub-kari", kari);
    await expect(
      handleDeclineOffer({ offerId: kari, reason: "kan_ikke" }, substituteAuth("sub-kari"), deps),
    ).rejects.toMatchObject({ code: "failed-precondition" });
    await expect(
      handleDeclineOffer({ offerId: kari, reason: "kan_ikke" }, substituteAuth("sub-per"), deps),
    ).rejects.toMatchObject({ code: "permission-denied" });
  });
});
