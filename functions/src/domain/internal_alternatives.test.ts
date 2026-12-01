import { describe, expect, it } from "vitest";
import { type AlternativesInput, internalAlternatives } from "./internal_alternatives";

// Thursday 19 November 2026 (weekday 4). Two lessons: 08:30 to 09:15 and
// 09:30 to 10:15 local, 07:30 to 08:15 and 08:30 to 09:15 UTC.

const lesson = (startsAt: string, endsAt: string) => ({
  startsAt,
  endsAt,
  className: "5A",
  subject: "norsk" as const,
  grade: 5,
  room: null,
  timetableEntryId: "tt",
});

const SHIFT: AlternativesInput["shift"] = {
  role: "laerer",
  date: "2026-11-19",
  lessons: [lesson("2026-11-19T07:30:00.000Z", "2026-11-19T08:15:00.000Z"), lesson("2026-11-19T08:30:00.000Z", "2026-11-19T09:15:00.000Z")],
};

const teacher = (id: string, overrides: Partial<{ role: "laerer" | "assistent" | "sfo"; active: boolean }> = {}) => ({
  id,
  data: { role: "laerer" as const, active: true, ...overrides },
});

const teaches = (staffId: string, startTime: string, endTime: string, overrides = {}) => ({
  staffId,
  weekday: 4,
  startTime,
  endTime,
  validFrom: "2026-08-17",
  validTo: null,
  ...overrides,
});

function input(overrides: Partial<AlternativesInput>): AlternativesInput {
  return { shift: SHIFT, timeZone: "Europe/Oslo", staff: [], timetable: [], awayStaffIds: ["staff-5a"], ...overrides };
}

describe("internalAlternatives", () => {
  it("finds teachers who are free for all or some lessons, all first", () => {
    const result = internalAlternatives(
      input({
        staff: [teacher("staff-5a"), teacher("staff-6a"), teacher("staff-6b"), teacher("staff-7a")],
        timetable: [
          teaches("staff-5a", "12:00", "12:45"),
          teaches("staff-6a", "08:30", "09:15"),
          teaches("staff-6b", "12:00", "12:45"),
          teaches("staff-7a", "08:30", "10:15"),
        ],
      }),
    );
    expect(result).toEqual([
      { staffId: "staff-6b", freeLessons: 2, allLessons: true },
      { staffId: "staff-6a", freeLessons: 1, allLessons: false },
    ]);
  });

  it("leaves out the absent person, others away, other roles and inactive staff", () => {
    const ids = ["staff-5a", "staff-away", "staff-ass", "staff-old"];
    const result = internalAlternatives(
      input({
        staff: [teacher("staff-5a"), teacher("staff-away"), teacher("staff-ass", { role: "assistent" }), teacher("staff-old", { active: false })],
        timetable: ids.map((id) => teaches(id, "12:00", "12:45")),
        awayStaffIds: ["staff-5a", "staff-away"],
      }),
    );
    expect(result).toEqual([]);
  });

  it("leaves out staff who teach nothing that day, like the principal", () => {
    const result = internalAlternatives(
      input({ staff: [teacher("staff-rektor"), teacher("staff-6a")], timetable: [teaches("staff-6a", "12:00", "12:45")] }),
    );
    expect(result.map((a) => a.staffId)).toEqual(["staff-6a"]);
  });

  it("only counts the timetable for that weekday and period of validity", () => {
    const result = internalAlternatives(
      input({
        staff: [teacher("staff-6a")],
        timetable: [
          teaches("staff-6a", "12:00", "12:45"),
          teaches("staff-6a", "08:30", "10:15", { weekday: 3 }),
          teaches("staff-6a", "08:30", "10:15", { validTo: "2026-10-31" }),
          teaches("staff-6a", "08:30", "10:15", { validFrom: "2026-12-01" }),
        ],
      }),
    );
    expect(result).toEqual([{ staffId: "staff-6a", freeLessons: 2, allLessons: true }]);
  });

  it("treats a lesson ending when the next starts as no collision", () => {
    const result = internalAlternatives(input({ staff: [teacher("staff-6a")], timetable: [teaches("staff-6a", "09:15", "09:30")] }));
    expect(result[0]).toEqual({ staffId: "staff-6a", freeLessons: 2, allLessons: true });
  });

  it("gives at most five", () => {
    const ids = ["a", "b", "c", "d", "e", "f"].map((id) => `staff-${id}`);
    const result = internalAlternatives(
      input({ staff: ids.map((id) => teacher(id)), timetable: ids.map((id) => teaches(id, "12:00", "12:45")) }),
    );
    expect(result).toHaveLength(5);
  });
});
