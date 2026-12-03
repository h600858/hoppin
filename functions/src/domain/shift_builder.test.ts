import { describe, expect, it } from "vitest";
import type { Absence, TimetableEntry } from "../generated/types";
import { validate } from "../schema/validate";
import { readFixture } from "../testing/fixtures";
import {
  type BuildInput,
  entriesOn,
  lessonFrom,
  localDatesOf,
  MAX_ABSENCE_DAYS,
  needsCover,
  planShiftsForAbsence,
} from "./shift_builder";

// The builder on Bjørkelia's real timetable. Anne (staff-5a) teaches 5A on
// Thursdays: 08:30 to 11:45 with a break at 10:00, lunch, then 12:30 to 14:00.
// Thursday 19 November 2026 is winter time, so 08:30 local is 07:30 UTC.

const OSLO = "Europe/Oslo";
const TIMETABLE = readFixture("bjorkelia/timetable.json") as { id: string; data: TimetableEntry }[];

/** Anne is away all of Thursday. Reported Wednesday evening. */
function absence(overrides: Partial<Absence> = {}): Absence {
  return {
    tenantId: "fjellvik",
    schoolId: "bjorkelia",
    staffId: "staff-5a",
    startsAt: "2026-11-18T23:00:00.000Z",
    endsAt: "2026-11-19T23:00:00.000Z",
    comment: null,
    substituteNote: null,
    source: "staff",
    status: "active",
    reportedAt: "2026-11-18T19:00:00.000Z",
    reportedBy: "staff-5a",
    ...overrides,
  };
}

function build(overrides: Partial<Absence> = {}, now = "2026-11-18T19:00:00.000Z", extra: Partial<BuildInput> = {}) {
  return planShiftsForAbsence({
    absenceId: "abs-1",
    absence: absence(overrides),
    timetable: TIMETABLE,
    timeZone: OSLO,
    now,
    ...extra,
  });
}

function shiftsOf(result: ReturnType<typeof build>) {
  if (result.kind !== "shifts") {
    throw new Error(`Expected shifts, got ${result.kind}`);
  }
  return result.shifts;
}

const localTimes = (lessons: { startsAt: string }[]) =>
  lessons.map((l) => new Date(l.startsAt).toLocaleTimeString("nb-NO", { timeZone: OSLO, hour: "2-digit", minute: "2-digit" }));

describe("planShiftsForAbsence", () => {
  it("turns a whole day away into one shift with every lesson that day", () => {
    const [shift, ...rest] = shiftsOf(build());
    expect(rest).toEqual([]);
    expect(shift!.id).toBe("abs-1_2026-11-19_laerer");
    expect(shift!.shift).toMatchObject({
      absenceId: "abs-1",
      date: "2026-11-19",
      role: "laerer",
      startsAt: "2026-11-19T07:30:00.000Z",
      endsAt: "2026-11-19T13:00:00.000Z",
      status: "pending",
      deadlineAt: null,
      requiresFormalCompetence: false,
      substituteNote: null,
      createdAt: "2026-11-18T19:00:00.000Z",
    });
    expect(localTimes(shift!.shift.lessons)).toEqual(["08:30", "09:15", "10:15", "11:00", "12:30", "13:15"]);
    expect(shift!.shift.lessons.map((l) => l.subject)).toEqual([
      "norsk",
      "matematikk",
      "naturfag",
      "samfunnsfag",
      "krle",
      "norsk",
    ]);
  });

  it("copies class, grade, room and where each lesson came from", () => {
    const [first] = shiftsOf(build())[0]!.shift.lessons;
    expect(first).toMatchObject({ className: "5A", grade: 5, room: "Rom 105" });
    expect(first!.timetableEntryId).toMatch(/^tt-/);
  });

  it("only produces shifts that pass the schema", () => {
    for (const { shift } of shiftsOf(build({ endsAt: "2026-11-21T23:00:00.000Z" }))) {
      expect(validate("shift", shift)).toEqual({ ok: true, value: shift });
    }
  });

  it("takes only the afternoon when the absence starts at lunch", () => {
    const [shift] = shiftsOf(build({ startsAt: "2026-11-19T11:00:00.000Z" }));
    expect(localTimes(shift!.shift.lessons)).toEqual(["12:30", "13:15"]);
    expect(shift!.shift.startsAt).toBe("2026-11-19T11:30:00.000Z");
  });

  it("takes a whole lesson that is only partly covered", () => {
    // Away from 09:30: the 09:15 lesson is taken whole.
    const [shift] = shiftsOf(build({ startsAt: "2026-11-19T08:30:00.000Z" }));
    expect(localTimes(shift!.shift.lessons)[0]).toBe("09:15");
  });

  it("leaves out lessons that have ended when the absence is reported, and keeps the one in progress", () => {
    // Reported 09:30 local: 08:30 is over, 09:15 has started.
    const [shift] = shiftsOf(build({}, "2026-11-19T08:30:00.000Z"));
    expect(localTimes(shift!.shift.lessons)).toEqual(["09:15", "10:15", "11:00", "12:30", "13:15"]);
  });

  it("gives no shift for a day where everything is over", () => {
    expect(shiftsOf(build({}, "2026-11-19T13:00:00.000Z"))).toEqual([]);
  });

  it("makes one shift per day for a longer absence, and none for the weekend", () => {
    // Thursday to Monday.
    const shifts = shiftsOf(build({ endsAt: "2026-11-23T23:00:00.000Z" }));
    expect(shifts.map((s) => s.shift.date)).toEqual(["2026-11-19", "2026-11-20", "2026-11-23"]);
  });

  it("makes one shift per role when the person has more than one role that day", () => {
    const timetable: BuildInput["timetable"] = [
      ...TIMETABLE,
      {
        id: "tt-extra-sfo",
        data: {
          ...TIMETABLE.find((e) => e.data.staffId === "staff-5a")!.data,
          role: "sfo",
          className: null,
          subject: null,
          grade: null,
          weekday: 4,
          startTime: "14:00",
          endTime: "16:00",
        },
      },
    ];
    const shifts = shiftsOf(build({}, undefined, { timetable }));
    expect(shifts.map((s) => s.id)).toEqual(["abs-1_2026-11-19_laerer", "abs-1_2026-11-19_sfo"]);
  });

  it("gives the same result every time", () => {
    expect(build({ endsAt: "2026-11-23T23:00:00.000Z" })).toEqual(build({ endsAt: "2026-11-23T23:00:00.000Z" }));
  });

  it("builds nothing for a withdrawn absence or one without a person", () => {
    expect(build({ status: "withdrawn" })).toEqual({ kind: "nothing", why: "withdrawn" });
    expect(build({ staffId: null })).toEqual({ kind: "nothing", why: "no_staff" });
  });

  it(`builds no shifts for more than ${MAX_ABSENCE_DAYS} days, it becomes a task for the admin`, () => {
    // 19 November to 2 December is 14 days, 3 December is the 15th.
    expect(build({ endsAt: "2026-12-02T23:00:00.000Z" }).kind).toBe("shifts");
    expect(build({ endsAt: "2026-12-03T23:00:00.000Z" })).toEqual({ kind: "long_absence" });
  });

  it("handles summer time: 08:30 local is 06:30 UTC in June", () => {
    // Monday 14 June 2027, the last week the timetable is valid.
    const [shift] = shiftsOf(
      build({ startsAt: "2027-06-13T22:00:00.000Z", endsAt: "2027-06-14T22:00:00.000Z" }, "2027-06-13T18:00:00.000Z"),
    );
    expect(shift!.shift.startsAt).toBe("2027-06-14T06:30:00.000Z");
  });
});

describe("helpers", () => {
  it("localDatesOf: endsAt is exclusive, so midnight does not add a day", () => {
    expect(localDatesOf(absence(), OSLO)).toEqual(["2026-11-19"]);
    expect(localDatesOf(absence({ endsAt: "2026-11-19T23:00:00.001Z" }), OSLO)).toEqual(["2026-11-19", "2026-11-20"]);
  });

  it("entriesOn: right person, right weekday, valid that day", () => {
    const thursday = entriesOn(TIMETABLE, "staff-5a", "2026-11-19");
    expect(thursday).toHaveLength(6);
    expect(thursday.every((e) => e.data.weekday === 4 && e.data.staffId === "staff-5a")).toBe(true);
    // The timetable is valid from 17 August 2026.
    expect(entriesOn(TIMETABLE, "staff-5a", "2026-08-13")).toEqual([]);
  });

  it("lessonFrom: local times to UTC on the date", () => {
    const entry = entriesOn(TIMETABLE, "staff-5a", "2026-11-19").find((e) => e.data.startTime === "08:30")!;
    expect(lessonFrom(entry, "2026-11-19", OSLO)).toMatchObject({
      startsAt: "2026-11-19T07:30:00.000Z",
      endsAt: "2026-11-19T08:15:00.000Z",
      timetableEntryId: entry.id,
    });
  });

  it("needsCover: overlapping and not ended", () => {
    const entry = entriesOn(TIMETABLE, "staff-5a", "2026-11-19").find((e) => e.data.startTime === "08:30")!;
    const lesson = lessonFrom(entry, "2026-11-19", OSLO);
    const day = absence();
    expect(needsCover(lesson, day, "2026-11-19T05:00:00.000Z")).toBe(true);
    expect(needsCover(lesson, day, lesson.endsAt)).toBe(false);
    expect(needsCover(lesson, absence({ startsAt: lesson.endsAt }), "2026-11-19T05:00:00.000Z")).toBe(false);
  });
});
