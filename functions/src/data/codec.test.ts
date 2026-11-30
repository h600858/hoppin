import { Timestamp } from "firebase-admin/firestore";
import { describe, expect, it } from "vitest";
import type { Assignment, CallResult, SchoolConfig, Shift, SubstituteStats } from "../generated/types";
import { readFixture } from "../testing/fixtures";
import { shift } from "../testing/matching_builders";
import { decode, encode, instantShape, InvalidDocumentError, timestampsToIso } from "./codec";

interface ExampleSet {
  valid: unknown[];
}

function firstValid<T>(name: string): T {
  return (readFixture(`models/${name}.json`) as ExampleSet).valid[0] as T;
}

describe("instantShape", () => {
  it("finds the instants in shift, also inside the lessons, and nothing else", () => {
    expect(instantShape("shift")).toEqual({
      object: {
        startsAt: "instant",
        endsAt: "instant",
        lessons: { array: { object: { startsAt: "instant", endsAt: "instant" } } },
        deadlineAt: "instant",
        assignedAt: "instant",
        createdAt: "instant",
      },
    });
  });

  it("follows nullable objects, like feedback in assignment", () => {
    const shape = instantShape("assignment");
    expect(shape).toMatchObject({ object: { feedback: { object: { givenAt: "instant" } } } });
  });

  it("follows $ref into another file, like the response in callResult", () => {
    expect(instantShape("callResult")).toMatchObject({
      object: { response: { object: { undoUntil: "instant" } }, createdAt: "instant" },
    });
  });

  it("leaves dates (YYYY-MM-DD) alone", () => {
    const shape = instantShape("substituteStats");
    expect(JSON.stringify(shape)).not.toContain("dates");
  });

  it("has no instants in a schema without them", () => {
    expect(instantShape("timetableEntry")).toBeNull();
  });
});

describe("encode", () => {
  it("turns instants into Timestamps and keeps the rest", () => {
    const data = encode("shift", shift({ deadlineAt: "2026-11-19T06:00:00.000Z" }));
    expect(data.startsAt).toBeInstanceOf(Timestamp);
    expect((data.startsAt as Timestamp).toDate().toISOString()).toBe("2026-11-19T07:30:00.000Z");
    expect(data.deadlineAt).toBeInstanceOf(Timestamp);
    expect(data.date).toBe("2026-11-19");
    expect(data.assignedAt).toBeNull();
    expect(data.status).toBe("offering");
    const [first] = data.lessons as { startsAt: unknown; className: unknown }[];
    expect(first!.startsAt).toBeInstanceOf(Timestamp);
    expect(first!.className).toBe("5A");
  });

  it("converts nested instants", () => {
    const assignment = firstValid<Assignment>("assignment");
    const withFeedback: Assignment = {
      ...assignment,
      feedback: { rating: 5, comment: null, givenBy: "staff-rektor", givenAt: "2026-11-20T12:00:00.000Z" },
    };
    const data = encode("assignment", withFeedback);
    expect((data.feedback as { givenAt: unknown }).givenAt).toBeInstanceOf(Timestamp);
  });

  it("converts the instant inside a oneOf response", () => {
    const result = firstValid<CallResult>("callResult");
    const data = encode("callResult", result);
    expect((data.response as { undoUntil: unknown }).undoUntil).toBeInstanceOf(Timestamp);
  });

  it("refuses an invalid document and says where", () => {
    const bad = { ...shift(), status: "tatt" } as unknown as Shift;
    expect(() => encode("shift", bad, "shifts/s1")).toThrow(InvalidDocumentError);
    expect(() => encode("shift", bad, "shifts/s1")).toThrow(/shifts\/s1/);
  });

  it("does not touch the input", () => {
    const input = shift();
    encode("shift", input);
    expect(input.startsAt).toBe("2026-11-19T07:30:00.000Z");
  });
});

describe("decode", () => {
  it("is the inverse of encode for every valid example", () => {
    for (const name of ["shift", "offer", "assignment", "decision", "schoolConfig", "callResult", "adminTask"] as const) {
      for (const doc of (readFixture(`models/${name}.json`) as ExampleSet).valid) {
        const typed = doc as never;
        const back = decode(name, `${name}/x`, encode(name, typed));
        // ISO text is normalised to milliseconds, which all examples already use.
        expect(back).toEqual(doc);
      }
    }
  });

  it("refuses a document that no longer matches the schema", () => {
    const config = firstValid<SchoolConfig>("schoolConfig");
    const data = { ...encode("schoolConfig", config), extra: 1 };
    expect(() => decode("schoolConfig", "schoolConfigs/bjorkelia", data)).toThrow(InvalidDocumentError);
  });

  it("refuses a missing document body", () => {
    expect(() => decode("shift", "shifts/x", undefined)).toThrow(InvalidDocumentError);
  });

  it("does not mistake text for a Timestamp", () => {
    const stats = firstValid<SubstituteStats>("substituteStats");
    expect(decode("substituteStats", "s/x", encode("substituteStats", stats))).toEqual(stats);
  });
});

describe("timestampsToIso", () => {
  it("converts at any depth", () => {
    const ts = Timestamp.fromDate(new Date("2026-11-19T05:00:00.000Z"));
    expect(timestampsToIso({ a: [{ b: ts }], c: "x" })).toEqual({ a: [{ b: "2026-11-19T05:00:00.000Z" }], c: "x" });
  });
});
