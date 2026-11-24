import { Timestamp } from "firebase-admin/firestore";
import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { shift } from "../testing/matching_builders";
import { put, seedBjorkelia, testDb } from "../testing/emulator";
import { isoToTimestamp, InvalidDocumentError } from "./codec";
import { collection, docRef } from "./collections";
import { readDoc, readDocs, readQuery } from "./docs";

const t = testDb("docs");
const { db } = t;

beforeEach(() => t.clear());
afterAll(() => t.close());

describe("docs against the emulator", () => {
  it("stores instants as Timestamps and reads them back as ISO text", async () => {
    await put(db, "shift", "s1", shift());
    const raw = (await docRef(db, "shift", "s1").get()).data()!;
    expect(raw.startsAt).toBeInstanceOf(Timestamp);
    expect(raw.date).toBe("2026-11-19");

    const read = await readDoc("shift", docRef(db, "shift", "s1"));
    expect(read).toEqual({ id: "s1", data: shift() });
  });

  it("returns null for a missing document", async () => {
    expect(await readDoc("shift", docRef(db, "shift", "nope"))).toBeNull();
  });

  it("can query on instants", async () => {
    await put(db, "shift", "early", shift());
    await put(db, "shift", "late", shift({ startsAt: "2026-11-19T12:00:00.000Z", endsAt: "2026-11-19T13:00:00.000Z" }));
    const query = collection(db, "shift").where("startsAt", ">", isoToTimestamp("2026-11-19T10:00:00.000Z"));
    const found = await readQuery("shift", query);
    expect(found.map((d) => d.id)).toEqual(["late"]);
  });

  it("reads many at once and leaves out missing ones", async () => {
    await put(db, "shift", "a", shift());
    const found = await readDocs(db, "shift", [docRef(db, "shift", "a"), docRef(db, "shift", "b")]);
    expect(found.map((d) => d.id)).toEqual(["a"]);
  });

  it("refuses to read a document that breaks the schema", async () => {
    await docRef(db, "shift", "bad").set({ status: "tatt" });
    await expect(readDoc("shift", docRef(db, "shift", "bad"))).rejects.toThrow(InvalidDocumentError);
  });

  it("seeds Bjørkelia through the codec", async () => {
    await seedBjorkelia(db);
    const subs = await readQuery("substitute", collection(db, "substitute"));
    expect(subs).toHaveLength(25);
    expect(await readDoc("schoolConfig", docRef(db, "schoolConfig", "bjorkelia"))).not.toBeNull();
  });
});
